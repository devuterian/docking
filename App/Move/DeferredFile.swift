import Foundation

/// 밖에서 복사만 하고, 집에 오면 Google 포토에 올릴 파일. 카드는 빠졌으니 복사본 경로를 기억한다.
nonisolated struct DeferredFile: Codable, Hashable, Sendable {
    let path: String
    let size: Int64
    let modified: Date

    var mediaFile: MediaFile {
        let url = URL(filePath: path)
        return MediaFile(url: url, size: size, modified: modified, kind: MediaKind(pathExtension: url.pathExtension))
    }
}
