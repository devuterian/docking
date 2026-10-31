import Foundation

/// 집에 오면 NAS로 옮길, 로컬 드라이브에 복사해 둔 날짜 폴더 하나.
nonisolated struct StagedFolder: Codable, Identifiable, Equatable, Sendable {
    var id: String { "\(root)|\(relative)" }
    /// 복사 위치 루트. 예: /Volumes/External/dslr
    let root: String
    /// 루트 기준 날짜 폴더. 예: 2026/2026-10-15
    let relative: String
    let volumeName: String
    /// 자동으로 옮길 수 없어서 라이트룸에서 직접 옮겨야 하는 이유. 있으면 다시 묻지 않는다.
    var blockedReason: String?

    var folderURL: URL { URL(filePath: root).appending(path: relative, directoryHint: .isDirectory) }
}
