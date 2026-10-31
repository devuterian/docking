import Foundation
import SQLite3

/// 라이트룸이 꺼져 있을 때 카탈로그에서 날짜 폴더의 위치를 NAS 루트로 옮긴다.
/// 폴더 행의 루트만 바꾸므로 그 안의 사진(보정, 별점, 키워드)은 그대로 따라간다.
/// 폴더는 절대 경로(루트 + 폴더 경로)로 찾는다. 안전하게 할 수 없는 경우는 손대지 않고 이유를 돌려준다.
nonisolated enum CatalogRelinker {
    enum Outcome: Sendable, Equatable {
        /// 폴더를 옮길 수 있다(점검) 또는 옮겼다(실행). 안의 사진 수.
        case movable(photos: Int)
        /// 카탈로그에 없는 폴더다. 파일만 옮기면 된다.
        case notInCatalog
        /// 손대지 않는다. 이유.
        case skipped(String)
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    /// 카탈로그를 바꾸지 않고 각 폴더를 옮길 수 있는지 본다. 라이트룸이 켜져 있어도 읽을 수 있게 immutable로 연다.
    /// 라이트룸이 켜져 있으면 최근 변경이 안 보일 수 있으니, 실제로 옮길 때 `move`가 다시 확인한다.
    static func inspect(catalog: URL, folders: [StagedFolder], targetRoot: URL) throws -> [URL: Outcome] {
        let db = try open(catalog, immutable: true)
        defer { sqlite3_close(db) }
        var outcomes: [URL: Outcome] = [:]
        for folder in folders {
            outcomes[folder.folderURL] = try evaluate(db, folder: folder, targetRoot: targetRoot).outcome
        }
        return outcomes
    }

    /// 실제로 옮긴다. 한 트랜잭션 안에서 다시 점검하고, 옮길 수 있는 폴더만 바꾼다.
    static func move(catalog: URL, folders: [StagedFolder], targetRoot: URL) throws -> [URL: Outcome] {
        let db = try open(catalog, immutable: false)
        defer { sqlite3_close(db) }
        try exec(db, "begin immediate")
        var outcomes: [URL: Outcome] = [:]
        do {
            for folder in folders {
                let plan = try evaluate(db, folder: folder, targetRoot: targetRoot)
                if case .movable = plan.outcome, let id = plan.folderID, let target = plan.targetRootID {
                    try exec(db, "update AgLibraryFolder set rootFolder = ?, pathFromRoot = ?, parentId = ? where id_local = ?",
                             [target, plan.targetPath, plan.parentValue ?? NSNull(), id])
                }
                outcomes[folder.folderURL] = plan.outcome
            }
            try exec(db, "commit")
        } catch {
            try? exec(db, "rollback")
            throw error
        }
        return outcomes
    }

    /// 카탈로그 무결성을 빠르게 확인한다.
    static func quickCheck(catalog: URL) -> Bool {
        guard let db = try? open(catalog, immutable: false) else { return false }
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "pragma quick_check", -1, &statement, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW, let text = sqlite3_column_text(statement, 0) else { return false }
        return String(cString: text) == "ok"
    }

    /// 열려 있는 카탈로그를 일관된 상태로 한 파일에 복사한다(WAL 내용까지 들어간다).
    static func backup(catalog: URL, to destination: URL) throws {
        let db = try open(catalog, immutable: false)
        defer { sqlite3_close(db) }
        try exec(db, "vacuum into ?", [destination.path])
    }

    // MARK: 내부

    private struct Plan {
        var outcome: Outcome
        var folderID: Int64?
        var targetRootID: Int64?
        var parentValue: Int64?
        var targetPath = ""
    }

    private static func evaluate(_ db: OpaquePointer, folder staged: StagedFolder, targetRoot: URL) throws -> Plan {
        let folderPath = slashed(staged.folderURL.standardizedFileURL.path)
        // 절대 경로로 찾는다. 루트가 상위 폴더든 날짜 폴더 자체든 찾을 수 있다.
        let rows = try queryRows(db, """
            select f.id_local, r.absolutePath, f.pathFromRoot from AgLibraryFolder f
            join AgLibraryRootFolder r on r.id_local = f.rootFolder
            where r.absolutePath || f.pathFromRoot = ?
            """, [folderPath])
        // 이 폴더 아래에 사진이 든 다른 폴더(하위 폴더나, 하위 경로를 루트로 둔 폴더)가 있으면 건드리지 않는다.
        let nested = try queryInt(db, """
            select count(*) from AgLibraryFolder f join AgLibraryRootFolder r on r.id_local = f.rootFolder
            where (r.absolutePath || f.pathFromRoot) like ? and (r.absolutePath || f.pathFromRoot) != ?
            """, [folderPath + "%", folderPath]) ?? 0
        guard let row = rows.first else {
            return Plan(outcome: nested > 0 ? .skipped(String(localized: "This folder has subfolders. Move it in Lightroom instead.")) : .notInCatalog)
        }
        guard rows.count == 1, nested == 0 else {
            return Plan(outcome: .skipped(String(localized: "This folder has subfolders. Move it in Lightroom instead.")))
        }
        let folderID = row.id
        // 날짜 폴더 자체가 라이트룸 루트면 옮기지 않는다.
        guard !row.path.isEmpty else {
            return Plan(outcome: .skipped(String(localized: "Lightroom manages this folder from a different place. Move it in Lightroom instead.")))
        }
        // NAS 쪽 경로는 라이트룸 루트가 아니라 복사 위치 루트 기준으로 정한다(예: 2026/2026-10-22/).
        // 라이트룸이 연도 폴더를 따로 루트로 잡아 `2026-10-22/`로만 들고 있어도 NAS에서는 연도 폴더 아래로 간다.
        let relative = slashed(staged.relative)
        guard (staged.relative as NSString).pathComponents.count >= 2 else {
            return Plan(outcome: .skipped(String(localized: "Lightroom manages this folder from a different place. Move it in Lightroom instead.")))
        }
        guard let target = try queryInt(db, "select id_local from AgLibraryRootFolder where absolutePath = ?", [slashed(targetRoot.path)]) else {
            return Plan(outcome: .skipped(String(localized: "The NAS folder isn’t in the Lightroom catalog yet.")))
        }
        if try queryInt(db, "select id_local from AgLibraryFolder where rootFolder = ? and pathFromRoot = ?", [target, relative]) != nil {
            return Plan(outcome: .skipped(String(localized: "Lightroom already has this date folder on the NAS. Move it in Lightroom instead.")))
        }
        let parentPath = slashed((relative as NSString).deletingLastPathComponent)
        guard let parent = try queryInt(db, "select id_local from AgLibraryFolder where rootFolder = ? and pathFromRoot = ?", [target, parentPath]) else {
            return Plan(outcome: .skipped(String(localized: "The year folder isn’t in Lightroom on the NAS yet. Move it in Lightroom instead.")))
        }
        let photos = try queryInt(db, "select count(*) from AgLibraryFile where folder = ?", [folderID]) ?? 0
        // 라이트룸은 폴더의 parentId를 대부분 비워 둔다. 대상 루트에서 쓰는 방식을 그대로 따른다.
        let total = try queryInt(db, "select count(*) from AgLibraryFolder where rootFolder = ?", [target]) ?? 0
        let withParent = try queryInt(db, "select count(*) from AgLibraryFolder where rootFolder = ? and parentId is not null", [target]) ?? 0
        return Plan(outcome: .movable(photos: Int(photos)), folderID: folderID, targetRootID: target,
                    parentValue: withParent * 2 > total ? parent : nil, targetPath: relative)
    }

    private static func open(_ catalog: URL, immutable: Bool) throws -> OpaquePointer {
        var db: OpaquePointer?
        let opened: Int32
        if immutable {
            var components = URLComponents()
            components.scheme = "file"
            components.path = catalog.path
            components.queryItems = [URLQueryItem(name: "mode", value: "ro"), URLQueryItem(name: "immutable", value: "1")]
            opened = sqlite3_open_v2(components.string ?? "", &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil)
        } else {
            opened = sqlite3_open_v2(catalog.path, &db, SQLITE_OPEN_READWRITE, nil)
        }
        guard opened == SQLITE_OK, let db else {
            sqlite3_close(db)
            throw Failure(description: "can't open catalog")
        }
        sqlite3_busy_timeout(db, 5000)
        return db
    }

    private static func slashed(_ path: String) -> String {
        path.hasSuffix("/") ? path : path + "/"
    }

    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private static func bind(_ statement: OpaquePointer?, _ values: [Any]) {
        for (index, value) in values.enumerated() {
            let position = Int32(index + 1)
            switch value {
            case let number as Int64: sqlite3_bind_int64(statement, position, number)
            case let number as Int: sqlite3_bind_int64(statement, position, Int64(number))
            case let text as String: sqlite3_bind_text(statement, position, text, -1, transient)
            default: sqlite3_bind_null(statement, position)
            }
        }
    }

    private struct Row {
        let id: Int64
        let root: String
        let path: String
    }

    private static func queryRows(_ db: OpaquePointer, _ sql: String, _ values: [Any]) throws -> [Row] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            throw Failure(description: String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }
        bind(statement, values)
        var rows: [Row] = []
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { break }
            guard step == SQLITE_ROW else { throw Failure(description: String(cString: sqlite3_errmsg(db))) }
            let root = sqlite3_column_text(statement, 1).map { String(cString: $0) } ?? ""
            let path = sqlite3_column_text(statement, 2).map { String(cString: $0) } ?? ""
            rows.append(Row(id: sqlite3_column_int64(statement, 0), root: root, path: path))
        }
        return rows
    }

    private static func queryInt(_ db: OpaquePointer, _ sql: String, _ values: [Any]) throws -> Int64? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            throw Failure(description: String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }
        bind(statement, values)
        switch sqlite3_step(statement) {
        case SQLITE_ROW: return sqlite3_column_int64(statement, 0)
        case SQLITE_DONE: return nil
        default: throw Failure(description: String(cString: sqlite3_errmsg(db)))
        }
    }

    private static func exec(_ db: OpaquePointer, _ sql: String, _ values: [Any] = []) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            throw Failure(description: String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }
        bind(statement, values)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw Failure(description: String(cString: sqlite3_errmsg(db)))
        }
    }
}
