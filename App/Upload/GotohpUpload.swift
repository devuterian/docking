import Foundation
import Synchronization

/// gotohp `upload` 한 번 실행. stderr의 debug 로그로 파일별 결과를 실시간으로 받고,
/// stdout·stderr를 끝까지 읽고 프로세스가 끝난 다음에야 `.finished`를 보낸다.
nonisolated final class GotohpUpload: Sendable {
    let events: AsyncStream<GotohpEvent>
    /// gotohp가 찍은 원본 로그 파일.
    let logURL: URL

    private let process: Process
    private let continuation: AsyncStream<GotohpEvent>.Continuation
    private let log: Mutex<FileHandle?>
    private let logLevel: LogLevel

    init(executable: URL, files: [URL], flags: [String], logLevel: LogLevel) {
        let process = Process()
        process.executableURL = executable
        process.arguments = ["upload"] + files.map(\.path) + flags
        self.process = process
        self.logLevel = logLevel
        (events, continuation) = AsyncStream.makeStream(of: GotohpEvent.self)

        let stamp = Date.now.ISO8601Format().replacing(":", with: "-")
        let logURL = AppPaths.gotohpLogs.appending(path: "gotohp-\(stamp)-\(UUID().uuidString.prefix(4)).log")
        self.logURL = logURL
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        log = Mutex(try? FileHandle(forWritingTo: logURL))
    }

    func start() throws {
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        let (exitCodes, exitContinuation) = AsyncStream.makeStream(of: Int32.self)
        process.terminationHandler = { finished in
            exitContinuation.yield(finished.terminationStatus)
            exitContinuation.finish()
            finished.terminationHandler = nil
        }
        try process.run()

        // 파이프에서 온 조각을 바로 넘긴다. FileHandle.bytes는 EOF까지 모아 두는 바람에 진행률이 끝에 한꺼번에 왔다.
        let stdoutChunks = Self.chunks(from: out.fileHandleForReading)
        let stderrChunks = Self.chunks(from: err.fileHandleForReading)
        Task.detached { [self] in
            async let stdout = Self.collect(stdoutChunks)
            async let stderrDone: Void = readLines(stderrChunks)
            let data = await stdout
            await stderrDone
            var exitCode: Int32 = -1
            for await code in exitCodes { exitCode = code }
            log.withLock { handle in
                try? handle?.write(contentsOf: data)
                try? handle?.close()
                handle = nil
            }
            continuation.yield(.finished(exitCode: exitCode, summary: GotohpSummary.decode(from: data)))
            continuation.finish()
        }
    }

    /// SIGTERM을 보내면 gotohp가 지금까지의 결과 JSON을 남기고 끝난다. 10초 안에 안 끝나면 강제로 끈다.
    func cancel() {
        Log.write("gotohp cancel requested running=\(process.isRunning) pid=\(process.processIdentifier)")
        guard process.isRunning else { return }
        process.terminate()
        let pid = process.processIdentifier
        Task { [process] in
            try? await Task.sleep(for: .seconds(10))
            if process.isRunning { kill(pid, SIGKILL) }
        }
    }

    /// 읽을 게 생길 때마다 조각을 내보내고, 빈 조각(EOF)이 오면 끝낸다.
    private static func chunks(from handle: FileHandle) -> AsyncStream<Data> {
        let (stream, continuation) = AsyncStream.makeStream(of: Data.self)
        handle.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                continuation.finish()
            } else {
                continuation.yield(data)
            }
        }
        return stream
    }

    private static func collect(_ chunks: AsyncStream<Data>) async -> Data {
        var data = Data()
        for await chunk in chunks { data.append(chunk) }
        return data
    }

    private func readLines(_ chunks: AsyncStream<Data>) async {
        var buffer = Data()
        for await chunk in chunks {
            buffer.append(chunk)
            while let newline = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                handleLine(String(decoding: buffer[..<newline], as: UTF8.self))
                buffer.removeSubrange(...newline)
            }
        }
        if !buffer.isEmpty { handleLine(String(decoding: buffer, as: UTF8.self)) }
    }

    private func handleLine(_ line: String) {
        if shouldLog(line) {
            log.withLock { try? $0?.write(contentsOf: Data((line + "\n").utf8)) }
        }
        guard let message = Logfmt.value("msg", in: line), let path = Logfmt.value("path", in: line) else { return }
        switch message {
        case "upload success":
            continuation.yield(.fileDone(path: path, success: true, error: nil))
        case "upload error":
            continuation.yield(.fileDone(path: path, success: false, error: Logfmt.value("error", in: line)))
        default:
            break
        }
    }

    private func shouldLog(_ line: String) -> Bool {
        guard let raw = Logfmt.value("level", in: line), let level = LogLevel(logValue: raw) else { return true }
        return level >= logLevel
    }
}
