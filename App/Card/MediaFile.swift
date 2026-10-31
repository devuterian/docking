import Foundation

nonisolated struct MediaFile: Hashable, Sendable {
    let url: URL
    let size: Int64
    let modified: Date
    let kind: MediaKind

    /// 이름과 크기로 같은 파일인지 본다. FAT 카드는 시간대가 바뀌면 수정 시각이 한 시간씩 밀려서 시각은 안 쓴다.
    var ledgerKey: String {
        "\(url.lastPathComponent)|\(size)"
    }
}
