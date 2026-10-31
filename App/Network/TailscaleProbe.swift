import Foundation

/// Tailscale이 NAS에 내부 주소로 직접 붙어 있는지 본다. Wi-Fi가 꺼져 있을 때(유선) 집인지 판단하는 데 쓴다.
nonisolated enum TailscaleProbe {
    static let executable = URL(filePath: "/Applications/Tailscale.app/Contents/MacOS/Tailscale")

    /// NAS 호스트 이름으로 찾은 피어의 현재 주소. 없으면 nil.
    /// 한동안 주고받은 게 없으면 Tailscale이 직접 연결을 닫아서 `CurAddr`가 빈 값이 된다.
    /// 그때는 ping으로 직접 연결을 다시 열고 한 번 더 본다. 그래도 비어 있으면 모르는 것으로 본다(밖이 아니다).
    @concurrent
    static func directAddress(toHost host: String) async -> String? {
        if let address = await currentAddress(ofHost: host) { return address }
        _ = await run(["ping", "-c", "5", "--timeout=2s", host], timeout: .seconds(12))
        return await currentAddress(ofHost: host)
    }

    nonisolated private static func currentAddress(ofHost host: String) async -> String? {
        guard let json = await run(["status", "--json"], timeout: .seconds(5)),
              let peers = json["Peer"] as? [String: [String: Any]] else { return nil }
        let wanted = host.lowercased()
        let peer = peers.values.first { ($0["HostName"] as? String)?.lowercased() == wanted }
        guard let address = peer?["CurAddr"] as? String, !address.isEmpty else { return nil }
        return address
    }

    /// 이 Mac이 인터넷에 나갈 때 쓰는 공인 IPv4 주소. `tailscale netcheck`가 STUN으로 잰다.
    @concurrent
    static func publicAddress() async -> String? {
        guard let json = await run(["netcheck", "--format=json"], timeout: .seconds(10)),
              let address = json["GlobalV4"] as? String else { return nil }
        return host(of: address)
    }

    /// NAS가 공인 주소로 붙어 있어도, 그 주소가 이 Mac의 공인 주소와 같으면 같은 공유기 뒤에 있는 것이다.
    /// 공유기가 내부 연결을 못 해 줘서 Tailscale이 공인 주소로 도는 경우다.
    static func isSameNetwork(peer: String, publicAddress: String?) -> Bool {
        guard let publicAddress else { return false }
        return host(of: peer) == publicAddress
    }

    /// "1.2.3.4:5678"에서 "1.2.3.4". IPv6는 "[::1]:5678"에서 "::1".
    static func host(of address: String) -> String {
        if address.hasPrefix("[") { return String(address.dropFirst().prefix { $0 != "]" }) }
        return address.split(separator: ":").first.map(String.init) ?? address
    }

    nonisolated private static func run(_ arguments: [String], timeout: Duration) async -> [String: Any]? {
        guard FileManager.default.isExecutableFile(atPath: executable.path) else { return nil }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let watchdog = Task {
            try? await Task.sleep(for: timeout)
            if process.isRunning { process.terminate() }
        }
        defer { watchdog.cancel() }
        var data = Data()
        do {
            for try await byte in pipe.fileHandleForReading.bytes { data.append(byte) }
        } catch {
            return nil
        }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    /// 192.168.x.x, 10.x.x.x, 172.16–31.x.x, IPv6 fd00::/8·fe80:: 같은 내부 주소인지.
    static func isPrivate(_ address: String) -> Bool {
        if address.hasPrefix("[") {
            let host = address.dropFirst().prefix { $0 != "]" }.lowercased()
            return host.hasPrefix("fd") || host.hasPrefix("fc") || host.hasPrefix("fe80")
        }
        let host = address.split(separator: ":").first.map(String.init) ?? address
        let parts = host.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4 else { return false }
        return parts[0] == 10 || (parts[0] == 192 && parts[1] == 168) || (parts[0] == 172 && (16...31).contains(parts[1]))
    }
}
