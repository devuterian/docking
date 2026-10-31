import AppKit

/// 설치된 gotohp CLI를 찾고 계정 목록을 읽는다.
enum Gotohp {
    static let bundleID = "com.xob0t.gotohp"
    /// 목록에서 숨기고 올리지 않을 계정 도메인(예: "@example.com").
    nonisolated static let blockedAccountDomains: [String] = []

    static var executableURL: URL? {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let executable = app.appending(path: "Contents/MacOS/gotohp")
        return FileManager.default.isExecutableFile(atPath: executable.path) ? executable : nil
    }

    /// `gotohp creds list` 출력에서 계정을 뽑는다. `* ` 표시가 활성 계정이다.
    /// 막힌 계정도 그대로 돌려준다. 활성 계정이 막힌 계정인지 알아야 하기 때문이다.
    /// gotohp가 멈추면(키체인 확인 창 등) 10초 뒤에 포기한다.
    @concurrent
    nonisolated static func accounts(executable: URL) async -> [GotohpAccount] {
        let process = Process()
        process.executableURL = executable
        process.arguments = ["creds", "list"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do { try process.run() } catch { return [] }
        let watchdog = Task {
            try? await Task.sleep(for: .seconds(10))
            if process.isRunning { process.terminate() }
        }
        var data = Data()
        do {
            for try await byte in pipe.fileHandleForReading.bytes { data.append(byte) }
        } catch {
            return []
        }
        watchdog.cancel()
        return String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap(parseAccount)
    }

    /// `gotohp --version` 결과. 로그에 남기려고 쓴다.
    @concurrent
    nonisolated static func version(executable: URL) async -> String? {
        let process = Process()
        process.executableURL = executable
        process.arguments = ["--version"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do { try process.run() } catch { return nil }
        var data = Data()
        do {
            for try await byte in pipe.fileHandleForReading.bytes { data.append(byte) }
        } catch {
            return nil
        }
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    nonisolated private static func parseAccount(_ raw: Substring) -> GotohpAccount? {
        let line = raw.trimmingCharacters(in: .whitespaces)
        let active = line.hasPrefix("* ")
        let email = active ? String(line.dropFirst(2)) : line
        guard email.contains("@"), !email.contains(" ") else { return nil }
        return GotohpAccount(email: email, isActive: active)
    }
}
