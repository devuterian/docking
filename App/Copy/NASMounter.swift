import Foundation
import NetFS
import Synchronization

/// SMB 공유를 키체인에 저장된 비밀번호로 조용히 붙인다. 창은 띄우지 않고, 작업을 취소하면 연결 시도도 멈춘다.
nonisolated enum NASMounter {
    /// 붙은 볼륨 경로. 실패하거나 취소되면 nil.
    static func mount(_ urlString: String) async -> URL? {
        guard let url = URL(string: urlString) else { return nil }
        // 요청 ID는 포인터라 Sendable이 아니어서 정수로 들고 있는다.
        let request = Mutex<Int>(0)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<URL?, Never>) in
                let openOptions = NSMutableDictionary()
                openOptions[kNAUIOptionKey] = kNAUIOptionNoUI
                var requestID: AsyncRequestID?
                let status = NetFSMountURLAsync(url as CFURL, nil, nil, nil, openOptions, nil, &requestID, DispatchQueue.global()) { result, _, mountPoints in
                    let points = mountPoints as? [String]
                    if result == 0, let path = points?.first {
                        continuation.resume(returning: URL(filePath: path, directoryHint: .isDirectory))
                    } else {
                        Log.write("nas mount failed status=\(result) url=\(urlString)")
                        continuation.resume(returning: nil)
                    }
                }
                if status != 0 {
                    Log.write("nas mount request failed status=\(status)")
                    continuation.resume(returning: nil)
                } else {
                    let raw = requestID.map { Int(bitPattern: $0) } ?? 0
                    request.withLock { $0 = raw }
                }
            }
        } onCancel: {
            let raw = request.withLock { $0 }
            if let id = AsyncRequestID(bitPattern: raw) { NetFSMountURLCancel(id) }
        }
    }
}
