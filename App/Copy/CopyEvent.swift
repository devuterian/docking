import Foundation

nonisolated enum CopyEvent: Sendable {
    /// 지금 파일에서 새로 쓴 바이트.
    case bytes(Int64)
    /// 지금 파일을 다시 읽어 검증하는 중.
    case verifying(String)
    case fileDone(path: String, destination: URL, outcome: CopyOutcome)
    case finished(cancelled: Bool)
}
