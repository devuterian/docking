import Foundation

/// 카드를 비운 결과.
nonisolated struct CleanupReport: Sendable {
    let mode: CardCleanupMode
    let cardName: String
    var deleted = 0
    var failures: [FailedFile] = []
    /// 포맷이나 이름 바꾸기가 안 됐을 때.
    var error: String?

    var isEverythingDone: Bool { error == nil && failures.isEmpty }
}
