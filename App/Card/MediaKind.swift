import Foundation

nonisolated enum MediaKind: Sendable {
    case photo, raw, video, other
    /// 복사만 하고 Google 포토에는 올리지 않는 파일. Google 포토가 받지 않거나, 올리면 같은 영상이 하나 더 생긴다.
    /// DJI의 LRF 프록시와 WAV 녹음, Insta360 원본(INSV·INSP·LRV). Osmo 360의 OSV는 MP4라서 동영상으로 올린다.
    case copyOnly

    var isUploadable: Bool { self != .copyOnly }

    private static let photoExtensions: Set<String> = ["jpg", "jpeg", "heic", "heif", "hif", "png", "gif", "webp", "tif", "tiff"]
    private static let rawExtensions: Set<String> = [
        "dng", "rw2", "arw", "srf", "sr2", "cr2", "cr3", "crw", "nef", "nrw", "raf", "orf", "pef", "srw", "x3f", "3fr", "iiq", "rwl",
    ]
    private static let copyOnlyExtensions: Set<String> = ["lrf", "wav", "insv", "insp", "lrv"]
    private static let videoExtensions: Set<String> = ["osv", "mov", "mp4", "m4v", "avi", "mts", "m2ts", "3gp", "mkv", "wmv", "mpg", "mpeg"]

    init(pathExtension: String) {
        let ext = pathExtension.lowercased()
        self = if Self.photoExtensions.contains(ext) {
            .photo
        } else if Self.rawExtensions.contains(ext) {
            .raw
        } else if Self.videoExtensions.contains(ext) {
            .video
        } else if Self.copyOnlyExtensions.contains(ext) {
            .copyOnly
        } else {
            .other
        }
    }
}
