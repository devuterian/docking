import Foundation
import SQLite3

/// 라이트룸 "이전 가져오기 설정"을 미리 읽어서, 창 없이 가져와도 파일이 제자리에 남는지 판단한다.
/// 설정은 카탈로그(AgImportDialog_*)와 환경설정(AgImport_*) 두 군데에 있다. 둘 다 안전해야 안전하다고 본다.
nonisolated struct LightroomImportSettings: Sendable {
    var behavior: String?
    var destination: String?
    var shootNameFormat: String?
    var useSubfolder: Bool?
    var renaming: Bool?
    var backup: Bool?

    /// 이 설정으로 `root` 아래 YYYY/YYYY-MM-DD 폴더를 가져오면 파일이 옮겨지거나 복사되지 않는지.
    /// - 추가 모드면 제자리 그대로다.
    /// - 복사·이동이라도 대상이 `root`이고, 날짜 형식이 같고, 하위 폴더·이름 바꾸기·백업이 꺼져 있으면 같은 자리로 가서 제자리와 같다.
    func isSafe(forCopyRoot root: URL) -> Bool {
        guard let behavior else { return false }
        // 라이트룸은 "추가"를 refInPlace로 저장한다.
        if behavior == "refInPlace" || behavior.lowercased().contains("add") { return true }
        guard behavior == "copyToLibrary" || behavior == "moveToLibrary" else { return false }
        guard let destination else { return false }
        let sameRoot = URL(filePath: destination).standardizedFileURL.path == root.standardizedFileURL.path
        return sameRoot && shootNameFormat == "%Y/%Y-%m-%d" && useSubfolder == false && renaming == false && backup == false
    }

    var summary: String {
        "behavior=\(behavior ?? "?") destination=\(destination ?? "?") format=\(shootNameFormat ?? "?") subfolder=\(useSubfolder.map(String.init) ?? "?") renaming=\(renaming.map(String.init) ?? "?") backup=\(backup.map(String.init) ?? "?")"
    }

    /// 환경설정에서 읽는다.
    static func fromPreferences() -> LightroomImportSettings {
        let defaults = UserDefaults(suiteName: LightroomBridge.bundleID)
        func flag(_ key: String) -> Bool? {
            guard let value = defaults?.object(forKey: key) else { return nil }
            return (value as? NSNumber)?.boolValue ?? ((value as? String).map { $0 == "1" || $0.lowercased() == "true" })
        }
        return LightroomImportSettings(
            behavior: defaults?.string(forKey: "AgImport_importBehavior"),
            destination: defaults?.string(forKey: "AgImport_importDestinationFolderPath"),
            shootNameFormat: defaults?.string(forKey: "AgImport_shootNameFormat"),
            useSubfolder: flag("AgImport_importDestinationUseSubfolder"),
            renaming: flag("AgImport_renamingTokensOn"),
            backup: flag("AgImport_doCopyToBackupFolder"))
    }

    /// 지금 열린 카탈로그에서 읽는다. 라이트룸이 쓰는 중이라 읽기 전용(immutable)으로 연다.
    static func fromCatalog() -> LightroomImportSettings? {
        guard let path = UserDefaults(suiteName: LightroomBridge.bundleID)?.string(forKey: "libraryToLoad20") else { return nil }
        var url = URLComponents()
        url.scheme = "file"
        url.path = path
        url.queryItems = [URLQueryItem(name: "mode", value: "ro"), URLQueryItem(name: "immutable", value: "1")]
        guard let uri = url.string else { return nil }
        var db: OpaquePointer?
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            sqlite3_close(db)
            return nil
        }
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        let sql = "select name, value from Adobe_variablesTable where name like 'AgImportDialog_%'"
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(statement) }
        var values: [String: String] = [:]
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let name = sqlite3_column_text(statement, 0), let value = sqlite3_column_text(statement, 1) else { continue }
            values[String(cString: name)] = String(cString: value)
        }
        func flag(_ key: String) -> Bool? { values[key].map { $0 == "1" || $0 == "1.0" || $0.lowercased() == "true" } }
        return LightroomImportSettings(
            behavior: values["AgImportDialog_importBehavior"],
            destination: values["AgImportDialog_importDestinationFolderPath"],
            shootNameFormat: values["AgImportDialog_shootNameFormat"],
            useSubfolder: flag("AgImportDialog_importDestinationUseSubfolder"),
            renaming: flag("AgImportDialog_renamingTokensOn"),
            backup: flag("AgImportDialog_doCopyToBackupFolder"))
    }
}
