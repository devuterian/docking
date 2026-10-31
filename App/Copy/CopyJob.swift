import Foundation
import Synchronization

/// 파일을 하나씩 순서대로 복사한다. 바이트 진행은 모아서 초당 10번까지만 보낸다.
/// 취소하면 지금 파일의 임시본을 지우고 멈춘다. NAS가 막혀 IO가 안 돌아오면 5초 뒤 결과를 기다리지 않고 끝낸다.
nonisolated final class CopyJob: Sendable {
    let events: AsyncStream<CopyEvent>
    private let continuation: AsyncStream<CopyEvent>.Continuation
    private let task: Task<Void, Never>

    init(items: [CopyItem], verify: Bool) {
        let (stream, continuation) = AsyncStream.makeStream(of: CopyEvent.self)
        events = stream
        self.continuation = continuation
        task = Task.detached(priority: .utility) {
            let pending = Mutex<(bytes: Int64, last: ContinuousClock.Instant)>((0, .now))
            func flush() {
                let bytes = pending.withLock { state -> Int64 in
                    let value = state.bytes
                    state.bytes = 0
                    state.last = .now
                    return value
                }
                if bytes > 0 { continuation.yield(.bytes(bytes)) }
            }
            items: for item in items {
                if Task.isCancelled { break }
                var outcome: CopyOutcome = .failed("")
                // NAS(SMB)는 이름 바꾸기 같은 데서 가끔 잠깐 실패한다. 2초 쉬고 한 번 더 한다.
                // 다시 할 때 정식 이름 자리에 같은 파일이 이미 있으면(이름 바꾸기는 됐는데 실패로 돌아온 경우) 그대로 인정한다.
                for attempt in 1...2 {
                    do {
                        outcome = try FileCopier.copy(item, verify: verify) { bytes in
                            let due = pending.withLock { state -> Bool in
                                state.bytes += bytes
                                return ContinuousClock.now - state.last >= .milliseconds(100)
                            }
                            if due { flush() }
                        } onVerify: {
                            flush()
                            continuation.yield(.verifying(item.file.url.path))
                        }
                        break
                    } catch is CancellationError {
                        break items
                    } catch {
                        outcome = .failed(error.localizedDescription)
                        guard attempt == 1 else { break }
                        do { try await Task.sleep(for: .seconds(2)) } catch { break items }
                    }
                }
                flush()
                continuation.yield(.fileDone(path: item.file.url.path, destination: item.destination, outcome: outcome))
            }
            continuation.yield(.finished(cancelled: Task.isCancelled))
            continuation.finish()
        }
    }

    func cancel() {
        task.cancel()
        Task { [continuation] in
            try? await Task.sleep(for: .seconds(5))
            continuation.yield(.finished(cancelled: true))
            continuation.finish()
        }
    }
}
