import Foundation
import Network
import Synchronization

/// gotohp 업로드 속도를 묶는 로컬 HTTP 프록시. gotohp에 `--proxy http://127.0.0.1:포트`로 넘긴다.
/// gotohp는 HTTPS만 쓰니 CONNECT만 받는다. 보내는 쪽(업로드)만 묶고 받는 쪽은 그대로 둔다.
/// 속도는 업로드 중에도 바꿀 수 있다. nil이면 묶지 않는다.
nonisolated final class UploadThrottle: Sendable {
    private struct Bucket {
        var bytesPerSecond: Double?
        /// 다음 조각을 보내도 되는 시각(systemUptime).
        var nextFree: TimeInterval = 0
    }

    private let listener: NWListener
    private let queue = DispatchQueue(label: "com.marierie.docking.oss.upload-throttle")
    private let bucket = Mutex(Bucket())

    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: parameters)
    }

    var bytesPerSecond: Double? {
        get { bucket.withLock { $0.bytesPerSecond } }
        set { bucket.withLock { $0 = Bucket(bytesPerSecond: newValue.flatMap { $0 > 0 ? $0 : nil }) } }
    }

    /// 듣기 시작하고 포트를 돌려준다.
    func start() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<UInt16, Error>) in
            let resumed = Mutex(false)
            let resume: @Sendable (Result<UInt16, Error>) -> Void = { result in
                guard resumed.withLock({ done in defer { done = true }; return !done }) else { return }
                continuation.resume(with: result)
            }
            listener.stateUpdateHandler = { [listener] state in
                switch state {
                case .ready:
                    if let port = listener.port?.rawValue { resume(.success(port)) }
                case .failed(let error):
                    resume(.failure(error))
                case .cancelled:
                    resume(.failure(CancellationError()))
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [self] connection in accept(connection) }
            listener.start(queue: queue)
        }
    }

    private func accept(_ client: NWConnection) {
        client.start(queue: queue)
        readHeader(client, buffer: Data())
    }

    private func readHeader(_ client: NWConnection, buffer: Data) {
        client.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [self] data, _, isComplete, error in
            var buffer = buffer
            if let data { buffer.append(data) }
            if let end = buffer.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: buffer[..<end.lowerBound], as: UTF8.self)
                open(client, head: head, rest: Data(buffer[end.upperBound...]))
            } else if error != nil || isComplete || buffer.count > 65536 {
                client.cancel()
            } else {
                readHeader(client, buffer: buffer)
            }
        }
    }

    private func open(_ client: NWConnection, head: String, rest: Data) {
        let parts = head.split(separator: "\r\n").first?.split(separator: " ") ?? []
        guard parts.count >= 2, parts[0].uppercased() == "CONNECT", let (host, port) = Self.hostPort(String(parts[1])) else {
            return reply(client, "HTTP/1.1 501 Not Implemented\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        }
        let server = NWConnection(host: NWEndpoint.Host(host), port: port, using: .tcp)
        server.stateUpdateHandler = { [self] state in
            switch state {
            case .ready:
                server.stateUpdateHandler = { state in
                    if case .failed = state { client.cancel() }
                }
                client.send(content: Data("HTTP/1.1 200 Connection Established\r\n\r\n".utf8), completion: .contentProcessed { [self] error in
                    guard error == nil else { return Self.close(client, server) }
                    // 헤더 뒤에 따라온 바이트(TLS 시작)가 있으면 먼저 넘긴다.
                    let begin: @Sendable () -> Void = { [self] in
                        pump(from: client, to: server, throttled: true)
                        pump(from: server, to: client, throttled: false)
                    }
                    if rest.isEmpty {
                        begin()
                    } else {
                        server.send(content: rest, completion: .contentProcessed { error in
                            error == nil ? begin() : Self.close(client, server)
                        })
                    }
                })
            case .failed, .waiting:
                server.stateUpdateHandler = nil
                server.cancel()
                reply(client, "HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
            default:
                break
            }
        }
        server.start(queue: queue)
    }

    private func pump(from source: NWConnection, to target: NWConnection, throttled: Bool) {
        let chunk = throttled ? chunkSize : 65536
        source.receive(minimumIncompleteLength: 1, maximumLength: chunk) { [self] data, _, isComplete, error in
            guard let data, !data.isEmpty else {
                if isComplete || error != nil { Self.finish(source, target) } else { pump(from: source, to: target, throttled: throttled) }
                return
            }
            let send: @Sendable () -> Void = { [self] in
                target.send(content: data, completion: .contentProcessed { [self] error in
                    if error != nil { return Self.close(source, target) }
                    if isComplete { return Self.finish(source, target) }
                    pump(from: source, to: target, throttled: throttled)
                })
            }
            let wait = throttled ? reserve(data.count) : 0
            if wait > 0 { queue.asyncAfter(deadline: .now() + wait, execute: send) } else { send() }
        }
    }

    /// 묶을 때는 0.05초 분량씩 읽는다. 한 번에 많이 보내면 순간적으로 대역폭을 다 쓴다.
    private var chunkSize: Int {
        guard let rate = bytesPerSecond else { return 65536 }
        return Int(min(65536, max(4096, rate / 20)))
    }

    /// 이만큼 보내기 전에 기다릴 시간. 토큰 버킷 대신 "다음에 보내도 되는 시각"을 밀어 둔다.
    private func reserve(_ bytes: Int) -> TimeInterval {
        bucket.withLock { bucket in
            guard let rate = bucket.bytesPerSecond else { return 0 }
            let now = ProcessInfo.processInfo.systemUptime
            let start = max(now, bucket.nextFree)
            bucket.nextFree = start + Double(bytes) / rate
            return start - now
        }
    }

    private func reply(_ client: NWConnection, _ text: String) {
        client.send(content: Data(text.utf8), completion: .contentProcessed { _ in client.cancel() })
    }

    /// 한쪽이 끝나면 남은 데이터를 보낸 다음 둘 다 닫는다.
    private static func finish(_ source: NWConnection, _ target: NWConnection) {
        target.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in
            close(source, target)
        })
    }

    private static func close(_ a: NWConnection, _ b: NWConnection) {
        a.cancel()
        b.cancel()
    }

    /// `host:443`, `[::1]:443`을 나눈다.
    private static func hostPort(_ authority: String) -> (String, NWEndpoint.Port)? {
        guard let colon = authority.lastIndex(of: ":"),
              let raw = UInt16(authority[authority.index(after: colon)...]),
              let port = NWEndpoint.Port(rawValue: raw) else { return nil }
        var host = String(authority[..<colon])
        if host.hasPrefix("[") && host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
        return host.isEmpty ? nil : (host, port)
    }
}
