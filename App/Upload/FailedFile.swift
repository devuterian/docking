import Foundation

/// 올리지 못한 파일 하나와 그 이유.
nonisolated struct FailedFile: Identifiable, Equatable, Sendable {
    let path: String
    let error: String
    var id: String { path }
    var name: String { URL(filePath: path).lastPathComponent }
}
