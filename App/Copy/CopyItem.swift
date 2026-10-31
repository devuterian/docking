import Foundation

/// 복사할 파일 하나와 그 파일이 들어갈 자리.
nonisolated struct CopyItem: Sendable {
    let file: MediaFile
    let destination: URL
}
