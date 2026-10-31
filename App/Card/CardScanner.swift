import Foundation

nonisolated enum CardScanner {
    @concurrent
    static func scan(_ card: CardVolume, options: ScanOptions) async -> CardSummary {
        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        var all: [MediaFile] = []
        let enumerator = FileManager.default.enumerator(at: card.dcim, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants])
        while let url = enumerator?.nextObject() as? URL {
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            if values.isDirectory == true {
                if options.excludePatterns.contains(where: { fnmatch($0, url.lastPathComponent, 0) == 0 }) {
                    enumerator?.skipDescendants()
                }
                continue
            }
            guard values.isRegularFile == true, !url.lastPathComponent.hasPrefix("._") else { continue }
            let kind = MediaKind(pathExtension: url.pathExtension)
            if kind == .other && !options.includeAllFileTypes { continue }
            let file = MediaFile(url: url, size: Int64(values.fileSize ?? 0), modified: values.contentModificationDate ?? .distantPast, kind: kind)
            all.append(file)
        }
        all.sort { $0.url.path < $1.url.path }
        let uploadable = all.filter(\.kind.isUploadable)
        let newFiles = options.ignoreLedger ? uploadable : uploadable.filter { !options.uploadedKeys.contains($0.ledgerKey) }
        return CardSummary(card: card, allFiles: all, newFiles: newFiles, knownCount: uploadable.count - newFiles.count,
                           copiedKeys: options.copiedKeys)
    }
}
