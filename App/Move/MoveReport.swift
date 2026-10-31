import Foundation

/// NAS로 옮기기를 마친 결과.
nonisolated struct MoveReport: Sendable {
    var progress: CopyProgress?
    var moved: [String] = []
    /// 자동으로 못 옮겨서 라이트룸에서 직접 옮겨야 하는 폴더와 이유.
    var skipped: [(folder: String, reason: String)] = []
    var catalogBackup: URL?
    var error: String?

    var isEverythingDone: Bool { error == nil && skipped.isEmpty && (progress?.isEverythingCopied ?? true) }
}
