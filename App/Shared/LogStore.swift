import AppKit

/// 로그 폴더 관리. 보관 용량을 넘으면 오래된 로그부터 지우고, 에이전트에게 넘기기 좋은 형태로 복사한다.
enum LogStore {
    /// 설정에서 고를 수 있는 보관 용량(MB).
    static let retentionChoices = [20, 100, 500, 1000]
    static let defaultRetentionMB = 100
    /// 클립보드에 넣을 최대 크기. 이보다 크면 앞뒤와 실패 줄만 남긴다.
    private static let clipboardLimit = 150_000

    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    static var systemVersion: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }

    /// 로그 폴더 전체가 `maxMB`를 넘으면 오래된 파일부터 지운다. 앱이 만든 로그만 다룬다.
    @concurrent
    nonisolated static func prune(maxMB: Int) async {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        guard let enumerator = fm.enumerator(at: AppPaths.logs, includingPropertiesForKeys: Array(keys)) else { return }
        var files: [(url: URL, size: Int, date: Date)] = []
        while let url = enumerator.nextObject() as? URL {
            guard url.pathExtension == "log",
                  let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
            files.append((url, values.fileSize ?? 0, values.contentModificationDate ?? .distantPast))
        }
        var total = files.reduce(0) { $0 + $1.size }
        let limit = maxMB * 1_000_000
        for file in files.sorted(by: { $0.date < $1.date }) where total > limit {
            // 지금 쓰는 앱 로그는 남긴다.
            if file.url.lastPathComponent == "docking.log" { continue }
            try? fm.removeItem(at: file.url)
            total -= file.size
        }
    }

    /// 세션 로그를 에이전트에게 붙여넣기 좋은 텍스트로 만들어 클립보드에 넣는다.
    static func copyToClipboard(_ url: URL, gotohpVersion: String?) {
        let body = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        let header = """
        # Docking session log
        app: Docking \(appVersion)
        macOS: \(systemVersion)
        gotohp: \(gotohpVersion ?? "unknown")
        log file: \(url.path)
        raw gotohp logs: \(AppPaths.gotohpLogs.path)

        """
        let text = header + trimmed(body)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// 너무 길면 앞 200줄, 실패·오류 줄 전부, 뒤 200줄만 남긴다.
    private static func trimmed(_ body: String) -> String {
        guard body.utf8.count > clipboardLimit else { return body }
        let lines = body.split(separator: "\n", omittingEmptySubsequences: false)
        let head = lines.prefix(200)
        let tail = lines.suffix(200)
        let middle = lines.dropFirst(200).dropLast(200)
        let problems = middle.filter { $0.contains(" FAIL ") || $0.contains(" ERROR ") || $0.contains(" WARN ") }
        var parts = Array(head)
        parts.append("… \(middle.count - problems.count) lines omitted (successful files) …")
        parts += problems.prefix(2000)
        parts.append("…")
        parts += tail
        return parts.joined(separator: "\n")
    }
}
