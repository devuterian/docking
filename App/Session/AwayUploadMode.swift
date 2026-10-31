import Foundation

/// 밖일 때 이번 카드를 Google 포토에 어떻게 올릴지. 묻기 화면에서 고른다.
nonisolated enum AwayUploadMode: Sendable {
    /// 전부 지금 올린다.
    case all
    /// JPG 같은 사진만 지금 올리고, RAW와 동영상은 집에서 복사본으로 올린다.
    case photosOnly
    /// 전부 집에서 복사본으로 올린다.
    case atHome

    /// 지금 올릴 파일인지.
    func uploadsNow(_ file: MediaFile) -> Bool {
        switch self {
        case .all: true
        case .photosOnly: file.kind == .photo
        case .atHome: false
        }
    }
}
