import Foundation

nonisolated enum GotohpEvent: Sendable {
    case fileDone(path: String, success: Bool, error: String?)
    case finished(exitCode: Int32, summary: GotohpSummary?)
}
