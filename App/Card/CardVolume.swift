import Foundation

/// SD 슬롯에 꽂힌, `DCIM` 폴더가 있는 볼륨.
nonisolated struct CardVolume: Equatable, Sendable {
    let url: URL
    let name: String
    let dcim: URL
}
