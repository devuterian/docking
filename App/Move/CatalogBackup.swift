import Foundation

/// 카탈로그를 고치기 전에 같은 폴더의 "Docking Backups"에 일관된 사본을 만든다. 최근 3개만 남긴다.
nonisolated enum CatalogBackup {
    @concurrent
    static func make(of catalog: URL) async throws -> URL {
        let fm = FileManager.default
        let folder = catalog.deletingLastPathComponent().appending(path: "Docking Backups", directoryHint: .isDirectory)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false).timeSeparator(.omitted).dateSeparator(.dash))
        let backup = folder.appending(path: "\(catalog.deletingPathExtension().lastPathComponent) \(stamp).lrcat")
        try CatalogRelinker.backup(catalog: catalog, to: backup)
        let old = ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "lrcat" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .dropFirst(3)
        for file in old { try? fm.trashItem(at: file, resultingItemURL: nil) }
        return backup
    }

    /// 백업으로 되돌린다. 임시 파일에 먼저 복사한 다음 바꿔치기해서, 실패해도 카탈로그가 사라지지 않게 한다.
    @concurrent
    static func restore(_ backup: URL, to catalog: URL) async throws {
        let fm = FileManager.default
        let staging = catalog.deletingLastPathComponent().appending(path: ".\(catalog.lastPathComponent).docking-restore")
        try? fm.removeItem(at: staging)
        try fm.copyItem(at: backup, to: staging)
        _ = try fm.replaceItemAt(catalog, withItemAt: staging)
        for suffix in ["-wal", "-shm"] { try? fm.removeItem(atPath: catalog.path + suffix) }
    }

    /// 라이트룸이 카탈로그를 열고 있으면 잠금 파일이 있다.
    static func isLocked(_ catalog: URL) -> Bool {
        FileManager.default.fileExists(atPath: catalog.path + ".lock")
    }

    static var currentCatalog: URL? {
        guard let path = UserDefaults(suiteName: LightroomBridge.bundleID)?.string(forKey: "libraryToLoad20") else { return nil }
        return URL(filePath: path).resolvingSymlinksInPath()
    }
}
