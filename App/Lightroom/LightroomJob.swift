import Foundation

/// 라이트룸에 넘길 작업 하나. 폴더마다 가져오기를 실행하고, 확인할 파일 목록을 같이 넘긴다.
nonisolated struct LightroomJob: Sendable {
    enum Mode: String, Sendable {
        /// 창 없이 이전 가져오기 설정으로 가져온다. 설정이 안전할 때만 쓴다.
        case auto
        /// 가져오기 창만 열어 준다. 사용자가 "추가"를 고른다.
        case ui
    }

    let id: String
    let mode: Mode
    let folders: [URL]
    /// 가져온 뒤 카탈로그에 있는지 확인할 파일. RAW 옆의 JPG는 RAW에 붙으니(사이드카) 뺀다.
    let files: [URL]

    private static let rawExtensions: Set<String> = [
        "dng", "rw2", "arw", "srf", "sr2", "cr2", "cr3", "crw", "nef", "nrw", "raf", "orf", "pef", "srw", "x3f", "3fr", "iiq", "rwl",
    ]

    init(copiedFiles: [URL], mode: Mode) {
        id = "\(Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false).timeSeparator(.omitted).dateSeparator(.omitted)))-\(UUID().uuidString.prefix(6))"
        self.mode = mode
        let all = Set(copiedFiles.map(\.standardizedFileURL))
        folders = Array(Set(all.map { $0.deletingLastPathComponent() })).sorted { $0.path < $1.path }
        let rawStems = Set(all.filter { Self.rawExtensions.contains($0.pathExtension.lowercased()) }.map { $0.deletingPathExtension().path })
        // 폴더마다 한 번만 읽어서, 디스크에 있는 RAW 이름을 모아 둔다.
        var diskRawStems: [URL: Set<String>] = [:]
        for folder in folders { diskRawStems[folder] = Self.rawStems(in: folder) }
        files = all.filter { url in
            let ext = url.pathExtension.lowercased()
            // LRF, WAV, OSV는 라이트룸이 가져오지 않는다. 확인 목록에 넣으면 빠졌다고 나온다.
            if MediaKind(pathExtension: ext) == .copyOnly || ext == "osv" { return false }
            guard ext == "jpg" || ext == "jpeg" else { return true }
            // 이번 작업에 RAW가 없어도 같은 폴더에 RAW가 이미 있으면 그 RAW에 붙는다. 따로 확인하면 못 찾고 단독 JPG를 만든다.
            let stem = url.deletingPathExtension().lastPathComponent
            return !rawStems.contains(url.deletingPathExtension().path)
                && !(diskRawStems[url.deletingLastPathComponent()]?.contains(stem) ?? false)
        }.sorted { $0.path < $1.path }
    }

    /// 폴더 안 RAW 파일들의 확장자 뺀 이름.
    private static func rawStems(in folder: URL) -> Set<String> {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return Set(names.compactMap { name in
            let url = URL(filePath: name)
            return rawExtensions.contains(url.pathExtension.lowercased()) ? url.deletingPathExtension().lastPathComponent : nil
        })
    }

    var fileContents: String {
        (["mode\t\(mode.rawValue)"] + folders.map { "folder\t\($0.path)" } + files.map { "file\t\($0.path)" }).joined(separator: "\n") + "\n"
    }
}
