import Foundation

/// 복사할 곳 설정. 볼륨 이름과 그 안의 폴더로 정한다. NAS는 안 붙어 있으면 SMB 주소로 붙인다.
nonisolated struct CopyDestination: Codable, Equatable, Sendable {
    var volumeName: String
    var subpath: String
    var mountURL: String?

    static let defaults: [CopyDestinationKind: CopyDestination] = [
        .nas: CopyDestination(volumeName: "photo", subpath: "dslr", mountURL: nil),
        .drive2: CopyDestination(volumeName: "External", subpath: "dslr", mountURL: nil),
        .drive: CopyDestination(volumeName: "Archive", subpath: "dslr", mountURL: nil),
    ]

    var volumeURL: URL { URL(filePath: "/Volumes/\(volumeName)", directoryHint: .isDirectory) }

    func root(onVolume volume: URL? = nil) -> URL {
        (volume ?? volumeURL).appending(path: subpath, directoryHint: .isDirectory)
    }

    /// 지금 붙어 있으면 볼륨 경로. 같은 이름의 빈 폴더만 남은 경우는 안 붙은 것으로 본다.
    /// NAS가 `/Volumes/photo-1`처럼 붙어도 찾을 수 있게 볼륨 이름으로도 비교한다.
    var mountedVolume: URL? {
        let mounted = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeNameKey], options: []) ?? []
        if let exact = mounted.first(where: { $0.standardizedFileURL.path == volumeURL.standardizedFileURL.path }) {
            return exact
        }
        return mounted.first { (try? $0.resourceValues(forKeys: [.volumeNameKey]))?.volumeName == volumeName }
    }

    /// 남은 공간. 네트워크 볼륨은 "중요한 용도" 값을 0으로 주는 경우가 있어서 둘 중 큰 값을 쓴다.
    static func freeBytes(on volume: URL) -> Int64? {
        let values = try? volume.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        let important = values?.volumeAvailableCapacityForImportantUsage ?? 0
        let plain = Int64(values?.volumeAvailableCapacity ?? 0)
        let best = max(important, plain)
        return best > 0 ? best : nil
    }

    /// 사용자가 고른 폴더에서 볼륨 이름과 하위 경로를 뽑는다.
    static func from(folder: URL, mountURL: String?) -> CopyDestination? {
        let parts = folder.standardizedFileURL.pathComponents
        guard parts.count >= 3, parts[1] == "Volumes" else { return nil }
        return CopyDestination(volumeName: parts[2], subpath: parts.dropFirst(3).joined(separator: "/"), mountURL: mountURL)
    }
}
