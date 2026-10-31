import Foundation

/// 처리가 끝난 카드를 비우기 전에 다시 확인한 결과.
nonisolated struct CardCheck: Sendable {
    /// 카메라 폴더 밖에 있는 폴더나 파일. 포맷하면 같이 지워진다.
    struct Extra: Identifiable, Sendable {
        let name: String
        let bytes: Int64
        var id: String { name }
        var isNintendo: Bool { name == "Nintendo" }
    }

    let card: CardVolume
    let disk: CardDisk.Info
    /// 복사본과 업로드를 확인한 카메라 파일. 지워도 되는 것.
    let verified: [MediaFile]
    /// 지우면 안 되는 이유. 비어 있어야 비울 수 있다.
    let blockers: [String]
    let extras: [Extra]
    /// 카메라 폴더 안에 있지만 처리하지 않은 파일. Lightroom이 만든 `.xmp` 같은 것.
    let leftovers: [URL]
    let leftoverBytes: Int64

    var newName: String { CardDisk.name(forBytes: disk.bytes) }
    var verifiedBytes: Int64 { verified.reduce(0) { $0 + $1.size } }
    var canClean: Bool { blockers.isEmpty }
    var hasOtherFiles: Bool { !extras.isEmpty || !leftovers.isEmpty }
}

nonisolated enum CardCleanupMode: Sendable {
    /// 확인한 카메라 파일만 지운다. 다른 파일은 그대로 둔다.
    case cameraFilesOnly
    /// 볼륨 전체를 exFAT로 다시 만든다.
    case format
}

nonisolated enum CardCleanup {
    /// 카메라가 쓰는 폴더. 이 밖에 있는 건 "다른 파일"로 본다.
    static let cameraFolders: Set<String> = ["DCIM", "PRIVATE", "MISC", "AVCHD"]
    /// 운영체제가 만드는 것. 점(.)으로 시작하는 이름도 무시한다.
    private static let systemItems: Set<String> = ["System Volume Information", "$RECYCLE.BIN"]

    /// 기록만 믿지 않고, 복사한 곳에 같은 크기의 파일이 지금 있는지 본다.
    /// `summary`는 카드를 방금 다시 훑은 것이어야 한다.
    @concurrent
    static func check(_ summary: CardSummary, disk: CardDisk.Info, uploadedKeys: Set<String>, copiedKeys: Set<String>,
                      destinations: [CopyDestination], requireUpload: Bool) async -> CardCheck {
        var verifiedPaths: Set<String> = []
        var reachable: Set<Int> = []
        for (index, destination) in destinations.enumerated() {
            guard let volume = destination.mountedVolume else { continue }
            reachable.insert(index)
            let recorded = summary.allFiles.filter { copiedKeys.contains(CardSummary.copyKey(destination, $0)) }
            guard !recorded.isEmpty else { continue }
            // 복사할 때와 같은 방법으로 자리를 정한다. 같은 크기의 파일이 이미 있으면 그 자리가 나온다.
            for item in await CopyPlanner.plan(recorded, root: destination.root(onVolume: volume)) {
                let size = (try? FileManager.default.attributesOfItem(atPath: item.destination.path))?[.size] as? Int64
                if size == item.file.size { verifiedPaths.insert(item.file.url.path) }
            }
        }

        var verified: [MediaFile] = []
        var notUploaded = 0, notCopied = 0, missing = 0, unreachable = 0
        for file in summary.allFiles {
            if requireUpload && file.kind.isUploadable && !uploadedKeys.contains(file.ledgerKey) {
                notUploaded += 1
                continue
            }
            if verifiedPaths.contains(file.url.path) {
                verified.append(file)
                continue
            }
            let recorded = destinations.indices.filter { copiedKeys.contains(CardSummary.copyKey(destinations[$0], file)) }
            if recorded.isEmpty { notCopied += 1 }
            else if recorded.contains(where: reachable.contains) { missing += 1 }
            else { unreachable += 1 }
        }
        var blockers: [String] = []
        if notUploaded > 0 { blockers.append(String(localized: "^[\(notUploaded) file](inflect: true) not uploaded to Google Photos")) }
        if notCopied > 0 { blockers.append(String(localized: "^[\(notCopied) file](inflect: true) not copied")) }
        if missing > 0 { blockers.append(String(localized: "^[\(missing) file](inflect: true) missing from where they were copied")) }
        if unreachable > 0 {
            blockers.append(String(localized: "Can’t check ^[\(unreachable) file](inflect: true) because the copy location isn’t connected"))
        }

        let (leftovers, leftoverBytes) = cameraLeftovers(on: summary.card, handled: Set(summary.allFiles.map(\.url.path)))
        return CardCheck(card: summary.card, disk: disk, verified: verified, blockers: blockers,
                         extras: extras(on: summary.card.url), leftovers: leftovers, leftoverBytes: leftoverBytes)
    }

    /// 확인한 카메라 파일과 그 `._` 파일을 지운다. SD 카드에는 휴지통이 없어서 바로 지운다.
    @concurrent
    static func deleteCameraFiles(_ files: [MediaFile]) async -> (deleted: Int, failed: [FailedFile]) {
        let fm = FileManager.default
        var deleted = 0
        var failed: [FailedFile] = []
        for file in files {
            do {
                try fm.removeItem(at: file.url)
                deleted += 1
            } catch {
                failed.append(FailedFile(path: file.url.path, error: error.localizedDescription))
            }
            let appleDouble = file.url.deletingLastPathComponent().appending(path: "._" + file.url.lastPathComponent)
            try? fm.removeItem(at: appleDouble)
        }
        return (deleted, failed)
    }

    private static func extras(on root: URL) -> [CardCheck.Extra] {
        let items = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return items
            .filter { url in
                let name = url.lastPathComponent
                return !name.hasPrefix(".") && !systemItems.contains(name) && !cameraFolders.contains(name.uppercased())
            }
            .map { CardCheck.Extra(name: $0.lastPathComponent, bytes: size(of: $0)) }
            .sorted { $0.bytes > $1.bytes }
    }

    /// 카메라 폴더에 남는 파일. DCIM에서는 처리 안 한 파일 전부, 다른 카메라 폴더에서는 처리 안 한 사진·동영상만.
    /// PRIVATE 같은 곳의 관리 파일은 카메라가 다시 만든다.
    private static func cameraLeftovers(on card: CardVolume, handled: Set<String>) -> ([URL], Int64) {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]
        let folders = ((try? FileManager.default.contentsOfDirectory(at: card.url, includingPropertiesForKeys: nil)) ?? [])
            .filter { cameraFolders.contains($0.lastPathComponent.uppercased()) }
        var leftovers: [URL] = []
        var bytes: Int64 = 0
        for folder in folders {
            let isDCIM = folder.lastPathComponent.uppercased() == "DCIM"
            let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])
            while let url = enumerator?.nextObject() as? URL {
                guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true,
                      !url.lastPathComponent.hasPrefix("._"), !handled.contains(url.path) else { continue }
                guard isDCIM || MediaKind(pathExtension: url.pathExtension) != .other else { continue }
                leftovers.append(url)
                bytes += Int64(values.fileSize ?? 0)
            }
        }
        return (leftovers, bytes)
    }

    private static func size(of url: URL) -> Int64 {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]
        guard let values = try? url.resourceValues(forKeys: Set(keys)) else { return 0 }
        if values.isRegularFile == true { return Int64(values.fileSize ?? 0) }
        var total: Int64 = 0
        let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys)
        while let child = enumerator?.nextObject() as? URL {
            total += Int64((try? child.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }
        return total
    }
}
