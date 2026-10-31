import Foundation

nonisolated enum AppPaths {
    static let support: URL = {
        let dir = URL.applicationSupportDirectory.appending(path: "Docking", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static let logs: URL = {
        let dir = URL.libraryDirectory.appending(path: "Logs/Docking", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// 카드 하나마다 하나씩 남기는 세션 로그.
    static let sessionLogs: URL = {
        let dir = logs.appending(path: "sessions", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// gotohp가 찍은 원본 로그.
    static let gotohpLogs: URL = {
        let dir = logs.appending(path: "gotohp", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
}
