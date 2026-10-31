import Foundation

/// 파일마다 `루트/YYYY/YYYY-MM-DD/파일이름` 자리를 정한다.
/// RAW와 JPG가 같은 폴더, 같은 이름이어야 라이트룸이 한 장으로 묶으니, 같은 이름(확장자 뺀)끼리는 묶어서 정한다.
nonisolated enum CopyPlanner {
    @concurrent
    static func plan(_ files: [MediaFile], root: URL) async -> [CopyItem] {
        // 원본 폴더 안에서 확장자만 다른 파일끼리 한 묶음.
        let groups = Dictionary(grouping: files) { $0.url.deletingPathExtension().path }
        var items: [CopyItem] = []
        for (_, group) in groups.sorted(by: { $0.key < $1.key }) {
            if Task.isCancelled { return [] }
            let days = group.map(CaptureDate.day(for:))
            // EXIF나 이름에서 날짜를 읽은 파일이 하나라도 있으면 그 날짜를 쓴다.
            let day = days.first(where: \.fromMetadata) ?? days[0]
            let folder = root.appending(path: day.year, directoryHint: .isDirectory).appending(path: day.day, directoryHint: .isDirectory)
            let suffix = freeSuffix(for: group, in: folder)
            for file in group {
                items.append(CopyItem(file: file, destination: folder.appending(path: name(file.url, suffix: suffix))))
            }
        }
        return items.sorted { $0.file.url.path < $1.file.url.path }
    }

    /// 묶음 전체에 붙일 접미사. 0이면 원래 이름. 각 파일 자리가 비어 있거나 크기가 같은(같은 파일일 수 있는) 첫 번호를 고른다.
    /// 크기가 같으면 복사할 때 해시로 확인해서, 같으면 건너뛰고 다르면 실패로 남긴다. 다른 파일을 덮어쓰지 않는다.
    private static func freeSuffix(for group: [MediaFile], in folder: URL) -> Int {
        let fm = FileManager.default
        for suffix in 0..<1000 {
            let fits = group.allSatisfy { file in
                let path = folder.appending(path: name(file.url, suffix: suffix)).path
                guard let size = (try? fm.attributesOfItem(atPath: path))?[.size] as? Int64 else { return true }
                return size == file.size
            }
            if fits { return suffix }
        }
        return 1000
    }

    private static func name(_ url: URL, suffix: Int) -> String {
        guard suffix > 0 else { return url.lastPathComponent }
        let stem = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        return ext.isEmpty ? "\(stem)-\(suffix)" : "\(stem)-\(suffix).\(ext)"
    }
}
