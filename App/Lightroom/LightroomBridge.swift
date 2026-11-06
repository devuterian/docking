import AppKit

/// Docking 플러그인을 통해 라이트룸 클래식에 사진을 등록한다.
/// 작업 파일을 쓰고 `lightroom://com.marierie.docking.oss/import?job=…`을 열면 플러그인이 가져오기를 실행한다.
enum LightroomBridge {
    nonisolated static let bundleID = "com.adobe.LightroomClassicCC7"
    static let pluginName = "Docking.lrplugin"

    static var jobsFolder: URL {
        let dir = AppPaths.support.appending(path: "lightroom/jobs", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var isInstalled: Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
    }

    static var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    static var modulesFolder: URL {
        URL.applicationSupportDirectory.appending(path: "Adobe/Lightroom/Modules", directoryHint: .isDirectory)
    }

    static var installedPlugin: URL { modulesFolder.appending(path: pluginName, directoryHint: .isDirectory) }

    private static var bundledPlugin: URL? {
        Bundle.main.url(forResource: "Docking", withExtension: "lrplugin")
    }

    /// 앱에 들어 있는 플러그인과 설치된 플러그인이 같은지. 다르면 다시 설치해야 한다.
    static var isPluginCurrent: Bool {
        guard let bundled = bundledPlugin else { return false }
        return pluginFingerprint(bundled) == pluginFingerprint(installedPlugin)
    }

    /// 플러그인을 라이트룸 Modules 폴더에 설치한다. 라이트룸이 켜져 있으면 미룬다(읽힌 옛 버전과 섞이지 않게).
    /// 임시 폴더에 먼저 복사한 다음 바꿔치기해서, 실패해도 플러그인이 사라지지 않게 한다.
    @discardableResult
    static func installPlugin(evenIfRunning: Bool = false) -> Bool {
        guard let bundled = bundledPlugin, evenIfRunning || !isRunning else { return false }
        let fm = FileManager.default
        let staging = modulesFolder.appending(path: ".\(pluginName).installing", directoryHint: .isDirectory)
        do {
            try fm.createDirectory(at: modulesFolder, withIntermediateDirectories: true)
            try? fm.removeItem(at: staging)
            try fm.copyItem(at: bundled, to: staging)
            if fm.fileExists(atPath: installedPlugin.path) {
                _ = try fm.replaceItemAt(installedPlugin, withItemAt: staging)
            } else {
                try fm.moveItem(at: staging, to: installedPlugin)
            }
            return true
        } catch {
            try? fm.removeItem(at: staging)
            Log.write("lightroom plugin install failed: \(error.localizedDescription)")
            return false
        }
    }

    private static func pluginFingerprint(_ folder: URL) -> String? {
        // Finder가 만드는 .DS_Store 같은 숨김 파일은 뺀다. 안 그러면 켤 때마다 다시 설치한다.
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { !$0.hasPrefix(".") }.sorted()
        guard !names.isEmpty else { return nil }
        var hasher = XXH64()
        for name in names {
            hasher.update(Data(name.utf8))
            if let data = try? Data(contentsOf: folder.appending(path: name)) { hasher.update(data) }
        }
        return String(hasher.finalize(), radix: 16)
    }

    /// 라이트룸 설정의 "메모리 카드가 감지되면 가져오기 대화 상자 표시"가 켜져 있는지.
    static var showsImportDialogForCards: Bool {
        let value = UserDefaults(suiteName: bundleID)?.string(forKey: "memoryCardDetectionAction")
        return value == "ImportBehavior_ShowImportDialog"
    }

    /// 작업 파일을 남긴다. 라이트룸이 꺼져 있어도 남겨 두면 켜졌을 때 처리한다.
    static func write(_ job: LightroomJob) throws {
        try job.fileContents.write(to: jobsFolder.appending(path: "\(job.id).txt"), atomically: true, encoding: .utf8)
    }

    static func resultURL(for job: LightroomJob) -> URL {
        jobsFolder.appending(path: "\(job.id).result")
    }

    /// 플러그인에 작업을 알린다. 카탈로그를 여는 중에 보낸 주소는 무시되니, 결과가 생길 때까지 몇 번 다시 보낸다.
    static func send(_ job: LightroomJob?) {
        var components = URLComponents()
        components.scheme = "lightroom"
        components.host = "com.marierie.docking.oss"
        components.path = "/import"
        if let job { components.queryItems = [URLQueryItem(name: "job", value: job.id)] }
        guard let url = components.url else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.open(url, configuration: configuration)
    }

    /// 결과 파일이 DONE이 될 때까지 기다린다. 중간 결과는 `onProgress`로 알려 준다.
    /// 2분 반이 지나도 결과 파일이 아예 없으면(플러그인이 아직 안 읽힘 등) 대기열에 남기고 빠져나온다.
    /// 끝까지 DONE이 안 오면 결과 파일을 지워서, 다음에 라이트룸이 켜질 때 다시 처리되게 한다.
    static func waitForResult(_ job: LightroomJob, timeout: Duration, onProgress: (LightroomResult) -> Void) async -> LightroomResult {
        let url = resultURL(for: job)
        let clock = ContinuousClock()
        let start = clock.now
        var lastSend = clock.now
        var started = false
        while clock.now - start < timeout {
            if Task.isCancelled { break }
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                started = true
                let result = LightroomResult.parse(text, folderCount: job.folders.count)
                if result.state == .done || result.state == .needsUser { return result }
                onProgress(result)
            } else if clock.now - start > .seconds(150) {
                return LightroomResult(state: .queued, expected: job.files.count, folderCount: job.folders.count)
            } else if clock.now - lastSend > .seconds(15) {
                // 아직 시작도 안 했으면 다시 알린다. 카탈로그를 여는 중에 보낸 주소는 무시된다.
                send(job)
                lastSend = clock.now
            }
            try? await Task.sleep(for: .seconds(started ? 2 : 1))
        }
        let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        var result = LightroomResult.parse(text, folderCount: job.folders.count)
        if result.state != .done && result.state != .needsUser {
            result.state = .timedOut
            try? FileManager.default.removeItem(at: url)
        }
        return result
    }

    /// 아직 처리 안 된(결과 파일이 없는) 작업이 있는지.
    static var hasUnstartedJobs: Bool { waitingJobCount > 0 }

    /// 처리가 끝난 지 7일 넘은 작업 파일은 지운다. 결과가 없는(대기 중인) 작업은 남긴다.
    static func cleanUpOldJobs() {
        let fm = FileManager.default
        let cutoff = Date.now.addingTimeInterval(-7 * 24 * 3600)
        let names = (try? fm.contentsOfDirectory(atPath: jobsFolder.path)) ?? []
        for name in names where name.hasSuffix(".result") {
            let result = jobsFolder.appending(path: name)
            guard let date = (try? fm.attributesOfItem(atPath: result.path))?[.modificationDate] as? Date, date < cutoff else { continue }
            try? fm.removeItem(at: result)
            try? fm.removeItem(at: jobsFolder.appending(path: String(name.dropLast(7)) + ".txt"))
        }
    }

    /// 폴더를 옮기면, 아직 처리 안 된 작업 파일이 가리키는 경로도 새 자리로 바꾼다.
    static func relocateJobs(from oldFolder: URL, to newFolder: URL) {
        let fm = FileManager.default
        let old = oldFolder.standardizedFileURL.path
        let new = newFolder.standardizedFileURL.path
        let names = (try? fm.contentsOfDirectory(atPath: jobsFolder.path)) ?? []
        for name in names where name.hasSuffix(".txt") {
            let id = String(name.dropLast(4))
            guard !fm.fileExists(atPath: jobsFolder.appending(path: "\(id).result").path) else { continue }
            let url = jobsFolder.appending(path: name)
            guard let text = try? String(contentsOf: url, encoding: .utf8), text.contains(old) else { continue }
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
                let parts = line.split(separator: "\t", maxSplits: 1)
                guard parts.count == 2 else { return String(line) }
                let path = String(parts[1])
                guard path == old || path.hasPrefix(old + "/") else { return String(line) }
                return "\(parts[0])\t\(new)\(path.dropFirst(old.count))"
            }
            try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        }
    }

    /// 아직 처리 안 된 작업에 적힌 파일 중 이 폴더 안에 있는 것.
    static func waitingFiles(in folder: URL) -> [URL] {
        let fm = FileManager.default
        let prefix = folder.standardizedFileURL.path + "/"
        let names = (try? fm.contentsOfDirectory(atPath: jobsFolder.path)) ?? []
        var files: [URL] = []
        for name in names where name.hasSuffix(".txt") {
            let id = String(name.dropLast(4))
            guard !fm.fileExists(atPath: jobsFolder.appending(path: "\(id).result").path),
                  let text = try? String(contentsOf: jobsFolder.appending(path: name), encoding: .utf8) else { continue }
            for line in text.split(separator: "\n") {
                let parts = line.split(separator: "\t", maxSplits: 1)
                guard parts.count == 2, parts[0] == "file", parts[1].hasPrefix(prefix) else { continue }
                files.append(URL(filePath: String(parts[1])))
            }
        }
        return files
    }

    /// 결과가 없는(아직 처리 안 된) 작업 수.
    static var waitingJobCount: Int {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: jobsFolder.path)) ?? []
        let results = Set(names.filter { $0.hasSuffix(".result") }.map { String($0.dropLast(7)) })
        return names.filter { $0.hasSuffix(".txt") && !results.contains(String($0.dropLast(4))) }.count
    }
}
