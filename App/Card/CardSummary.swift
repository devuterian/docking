import Foundation

nonisolated struct CardSummary: Sendable {
    let card: CardVolume
    /// 카드에 있는 사진·동영상 전부.
    let allFiles: [MediaFile]
    /// 아직 Google 포토에 안 올린 파일.
    let newFiles: [MediaFile]
    let knownCount: Int
    let copiedKeys: Set<String>

    var newBytes: Int64 { newFiles.reduce(0) { $0 + $1.size } }
    var photoCount: Int { newFiles.count { $0.kind == .photo } }
    var rawCount: Int { newFiles.count { $0.kind == .raw } }
    var videoCount: Int { newFiles.count { $0.kind == .video } }
    var otherCount: Int { newFiles.count { $0.kind == .other } }

    /// 그곳에 아직 복사 안 한 파일.
    func filesToCopy(to destination: CopyDestination) -> [MediaFile] {
        allFiles.filter { !copiedKeys.contains(Self.copyKey(destination, $0)) }
    }

    /// 볼륨 이름과 폴더까지 넣는다. 설정에서 폴더를 바꾸면 그곳은 처음 복사하는 곳으로 본다.
    static func copyKey(_ destination: CopyDestination, _ file: MediaFile) -> String {
        "\(destination.volumeName)/\(destination.subpath)|\(file.ledgerKey)"
    }

    /// 같은 카드에서 올릴 파일만 바꾼 요약.
    func withNewFiles(_ files: [MediaFile]) -> CardSummary {
        CardSummary(card: card, allFiles: allFiles, newFiles: files, knownCount: knownCount, copiedKeys: copiedKeys)
    }

    func limited(to count: Int) -> CardSummary {
        let kept = Array(allFiles.prefix(count))
        let keptPaths = Set(kept.map(\.url.path))
        return CardSummary(card: card, allFiles: kept, newFiles: newFiles.filter { keptPaths.contains($0.url.path) },
                           knownCount: knownCount, copiedKeys: copiedKeys)
    }
}
