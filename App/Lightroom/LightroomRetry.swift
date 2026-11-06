import AppKit

/// 밀린 라이트룸 작업을 다시 알리고, 끝내 못 넣은 작업은 설정의 "알림 명령"으로 알린다.
/// 플러그인은 폴더를 못 읽으면(밖이라 NAS가 안 붙음, 드라이브 빠짐) 작업을 대기로 돌린다.
/// 그래서 드라이브가 붙을 때와, 밀린 작업이 있는 동안 10분마다 라이트룸에 다시 알린다.
final class LightroomRetry {
    private var observer: NSObjectProtocol?
    private var timer: Timer?
    /// 이만큼 지나도 못 넣은 작업은 한 번 알린다.
    private static let staleAfter: TimeInterval = 24 * 3600
    /// 가져오기 창을 열어 준 작업은 이만큼 지난 뒤에 다 들어갔는지 확인한다.
    private static let checkWindowAfter: TimeInterval = 3600
    /// 확인이 겹치지 않게 한다(마운트와 타이머가 같이 올 수 있다).
    private var checking = false

    init() {
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didMountNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.poke(after: 15) }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poke(after: 0) }
        }
        timer?.tolerance = 60
        // 이 기능을 넣기 전에 끝난 작업은 알리지 않는다.
        markOldFailuresSeen()
    }

    isolated deinit {
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        timer?.invalidate()
    }

    private func poke(after seconds: Int) {
        Task {
            if seconds > 0 { try? await Task.sleep(for: .seconds(seconds)) }
            if LightroomBridge.isRunning && LightroomBridge.hasUnstartedJobs {
                Log.write("lightroom retry: \(LightroomBridge.waitingJobCount) waiting job(s), poking plugin")
                LightroomBridge.send(nil)
            }
            await notifyFailures()
        }
    }

    // MARK: 알림

    private var folder: URL { LightroomBridge.jobsFolder }

    private func marker(_ id: String) -> URL { folder.appending(path: "\(id).notified") }

    private func markOldFailuresSeen() {
        let key = "lightroomRetryMarkedOld"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        for id in jobIDs() { try? Data().write(to: marker(id)) }
        UserDefaults.standard.set(true, forKey: key)
    }

    private func jobIDs() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0.hasSuffix(".txt") }.map { String($0.dropLast(4)) }.sorted()
    }

    private func notifyFailures() async {
        guard !checking else { return }
        checking = true
        defer { checking = false }
        let fm = FileManager.default
        // 작업 파일이 정리돼서 없어진 표시는 같이 지운다.
        let ids = Set(jobIDs())
        for name in (try? fm.contentsOfDirectory(atPath: folder.path)) ?? [] where name.hasSuffix(".notified") || name.hasSuffix(".verify") {
            let id = String(name.split(separator: ".").first ?? "")
            if !ids.contains(id) { try? fm.removeItem(at: folder.appending(path: name)) }
        }
        for id in ids.sorted() where !fm.fileExists(atPath: marker(id).path) {
            let jobURL = folder.appending(path: "\(id).txt")
            let jobText = (try? String(contentsOf: jobURL, encoding: .utf8)) ?? ""
            let folders = jobText.split(separator: "\n").compactMap { line -> String? in
                line.hasPrefix("folder\t") ? String(line.dropFirst(7)) : nil
            }
            let names = folders.map { URL(filePath: $0).lastPathComponent }.joined(separator: ", ")
            var message: String?
            if let text = try? String(contentsOf: folder.appending(path: "\(id).result"), encoding: .utf8) {
                let result = LightroomResult.parse(text, folderCount: folders.count)
                if result.state == .needsUser {
                    // 가져오기 창에서 사용자가 다 넣었는지는 나중에 카탈로그에서 센다.
                    guard let text = await importWindowMessage(id: id, names: names) else { continue }
                    message = text
                } else {
                guard result.state == .done, !result.errors.isEmpty || !result.missing.isEmpty else { continue }
                var lines = [String(localized: "Couldn’t add all photos to Lightroom"), String(localized: "Folders: \(names)")]
                if result.expected > 0 { lines.append(String(localized: "Only \(result.registered) of \(result.expected) were added")) }
                if let error = result.errors.first { lines.append(String(localized: "Error: \(error)")) }
                lines.append(String(localized: "Import the folder again in Lightroom Classic."))
                lines.append(String(localized: "Log: \(folder.appending(path: "\(id).result").path)"))
                message = lines.joined(separator: "\n")
                }
            } else if let created = (try? fm.attributesOfItem(atPath: jobURL.path))?[.creationDate] as? Date,
                      Date.now.timeIntervalSince(created) > Self.staleAfter {
                let missing = folders.filter { !fm.fileExists(atPath: $0) }
                let why = missing.isEmpty
                    ? String(localized: "Lightroom Classic was closed or hasn’t processed the job yet.")
                    : String(localized: "Can’t find the folder: \(missing.joined(separator: ", "))")
                message = [String(localized: "Photos aren’t in Lightroom yet"), String(localized: "Folders: \(names)"), why,
                           String(localized: "Docking tries again when the drive is connected.")].joined(separator: "\n")
            }
            guard let message else { continue }
            Log.write("lightroom retry: notifying job=\(id)")
            // 보내는 동안 다음 확인이 같은 작업을 또 보내지 않게 먼저 표시하고, 실패하면 지운다.
            try? Data().write(to: marker(id))
            if await !send(message) { try? fm.removeItem(at: marker(id)) }
        }
    }

    /// 지금 켜진 라이트룸이 verify를 아는 플러그인을 읽었는지. 플러그인이 읽힐 때 남기는 표시 파일이
    /// 라이트룸이 켜진 뒤에 써졌으면 새 플러그인이다. 예전 플러그인에 verify를 보내면 가져오기로 처리해서 창이 뜰 수 있다.
    private var pluginKnowsVerify: Bool {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: LightroomBridge.bundleID).first,
              let launched = app.launchDate,
              let written = (try? FileManager.default.attributesOfItem(atPath: folder.appending(path: "plugin.loaded").path))?[.modificationDate] as? Date
        else { return false }
        return written >= launched
    }

    /// 가져오기 창만 열어 준 작업이 다 들어갔는지 플러그인에 세 보게 한다. 빠진 게 있으면 알릴 문구를 돌려준다.
    /// 다 들어갔으면 조용히 끝난 것으로 표시한다. 아직 확인할 때가 아니거나 라이트룸이 꺼져 있으면 nil.
    private func importWindowMessage(id: String, names: String) async -> String? {
        let fm = FileManager.default
        let resultURL = folder.appending(path: "\(id).result")
        guard pluginKnowsVerify,
              let date = (try? fm.attributesOfItem(atPath: resultURL.path))?[.modificationDate] as? Date,
              Date.now.timeIntervalSince(date) > Self.checkWindowAfter else { return nil }
        let verifyURL = folder.appending(path: "\(id).verify")
        try? fm.removeItem(at: verifyURL)
        var components = URLComponents()
        components.scheme = "lightroom"
        components.host = "com.marierie.docking.oss"
        components.path = "/verify"
        components.queryItems = [URLQueryItem(name: "job", value: id)]
        guard let url = components.url else { return nil }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        _ = try? await NSWorkspace.shared.open(url, configuration: configuration)
        var text = ""
        for _ in 0..<60 {
            try? await Task.sleep(for: .seconds(1))
            text = (try? String(contentsOf: verifyURL, encoding: .utf8)) ?? ""
            if text.contains("DONE") { break }
        }
        try? fm.removeItem(at: verifyURL)
        guard text.contains("DONE") else { return nil }
        let lines = text.split(separator: "\n")
        let missing = lines.filter { $0.hasPrefix("MISSING ") }.count
        let expected = lines.first.flatMap { line in
            line.range(of: "expected=").flatMap { Int(line[$0.upperBound...].prefix { $0.isNumber }) }
        } ?? 0
        Log.write("lightroom retry: import window job=\(id) missing=\(missing)/\(expected)")
        guard missing > 0 else {
            try? Data().write(to: marker(id))
            return nil
        }
        return [String(localized: "Some photos weren’t added from the import window"), String(localized: "Folders: \(names)"),
                String(localized: "\(missing) of \(expected) are missing"),
                String(localized: "Import the folder again in Lightroom Classic. If you set the import option to Add, Docking imports without the window next time.")]
            .joined(separator: "\n")
    }

    /// 설정의 알림 명령을 실행한다. 비어 있으면 로그만 남긴다. 제목과 내용은 환경 변수로 넘긴다.
    /// 메인 스레드를 막지 않게 따로 돌린다.
    private func send(_ message: String) async -> Bool {
        let command = AppSettings.shared.lightroomAlertCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !command.isEmpty else {
            Log.write("lightroom retry: no alert command, message not sent: \(message)")
            return true
        }
        let lines = message.split(separator: "\n", maxSplits: 1).map(String.init)
        return await Task.detached {
            let process = Process()
            process.executableURL = URL(filePath: "/bin/zsh")
            process.arguments = ["-lc", command]
            var environment = ProcessInfo.processInfo.environment
            environment["DOCKING_ALERT_TITLE"] = lines[0]
            environment["DOCKING_ALERT_MESSAGE"] = lines.count > 1 ? lines[1] : ""
            process.environment = environment
            do {
                try process.run()
                process.waitUntilExit()
                if process.terminationStatus == 0 { return true }
                Log.write("lightroom retry: alert command exit \(process.terminationStatus)")
            } catch {
                Log.write("lightroom retry: alert command failed \(error.localizedDescription)")
            }
            return false
        }.value
    }
}
