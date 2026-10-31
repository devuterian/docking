import Foundation

/// 복사 하나의 진행 상태. 파일 단위로 결과를 기록하고, 바이트는 조각마다 올려서 속도가 부드럽게 보인다.
nonisolated struct CopyProgress: Sendable {
    let kind: CopyDestinationKind
    let destinationName: String
    let root: URL
    let files: [MediaFile]
    let totalBytes: Int64
    /// NAS로 옮기는 중이면 true. 화면 문구만 다르다.
    var isMove = false
    /// 원본 경로 → 복사된 자리. 나중에 올릴 파일을 기억할 때 쓴다.
    private(set) var destinationsBySource: [String: URL] = [:]
    private(set) var copied: Set<String> = []
    private(set) var alreadyThere: Set<String> = []
    private(set) var failed: [String: String] = [:]
    /// 복사됐거나 이미 있던 파일이 놓인 자리. 라이트룸에 등록할 때 쓴다.
    private(set) var savedDestinations: [URL] = []
    private(set) var doneBytes: Int64 = 0
    var verifyingName: String?
    var started = Date.now
    var finished: Date?
    var stopping = false
    var end: UploadEnd?
    private(set) var meter = ThroughputMeter(window: 6)
    private var finishedFileBytes: Int64 = 0
    /// 실제로 쓴 바이트. 이미 있던 파일은 빼서 속도와 예상 시간이 부풀지 않게 한다.
    private(set) var transferredBytes: Int64 = 0

    init(kind: CopyDestinationKind, destinationName: String, root: URL, files: [MediaFile]) {
        self.kind = kind
        self.destinationName = destinationName
        self.root = root
        self.files = files
        totalBytes = files.reduce(0) { $0 + $1.size }
    }

    var totalFiles: Int { files.count }
    var doneFiles: Int { copied.count + alreadyThere.count + failed.count }
    var savedFiles: Int { copied.count + alreadyThere.count }
    var isEverythingCopied: Bool { savedFiles == totalFiles }

    var failures: [FailedFile] {
        var list = failed.map { FailedFile(path: $0.key, error: $0.value) }
        if end != nil {
            let reason = switch end {
            case .stopped: String(localized: "Not copied because you stopped.")
            case .cardRemoved: String(localized: "Not copied because the card was removed.")
            default: String(localized: "Not copied.")
            }
            list += files
                .filter { !copied.contains($0.url.path) && !alreadyThere.contains($0.url.path) && failed[$0.url.path] == nil }
                .map { FailedFile(path: $0.url.path, error: reason) }
        }
        return list.sorted { $0.path < $1.path }
    }

    var fraction: Double { totalBytes > 0 ? min(1, Double(doneBytes) / Double(totalBytes)) : 0 }
    var elapsed: TimeInterval { (finished ?? .now).timeIntervalSince(started) }
    var bytesPerSecond: Double? { meter.bytesPerSecond }
    var averageBytesPerSecond: Double? { elapsed > 0 && transferredBytes > 0 ? Double(transferredBytes) / elapsed : nil }
    var failedCount: Int { failed.count }

    var remaining: TimeInterval? {
        guard elapsed > 3, let rate = bytesPerSecond ?? averageBytesPerSecond, rate > 0 else { return nil }
        return Double(totalBytes - doneBytes) / rate
    }

    mutating func addBytes(_ bytes: Int64) {
        doneBytes += bytes
        transferredBytes += bytes
        meter.record(totalBytes: transferredBytes)
    }

    /// 복사됐다고 기록했는데 그 자리에 없는 파일. 다시 복사하기 전에 기록에서 뺀다.
    mutating func forget(_ file: MediaFile) {
        let path = file.url.path
        copied.remove(path)
        alreadyThere.remove(path)
        if let destination = destinationsBySource.removeValue(forKey: path) {
            savedDestinations.removeAll { $0 == destination }
        }
        finishedFileBytes -= file.size
        doneBytes = finishedFileBytes
    }

    /// 파일 하나가 끝났을 때. 진행 바이트를 파일 크기에 맞춰 바로잡는다.
    mutating func record(_ file: MediaFile, destination: URL, outcome: CopyOutcome) {
        verifyingName = nil
        let path = file.url.path
        switch outcome {
        case .copied:
            copied.insert(path)
            savedDestinations.append(destination)
            destinationsBySource[path] = destination
        case .alreadyThere:
            alreadyThere.insert(path)
            savedDestinations.append(destination)
            destinationsBySource[path] = destination
        case .failed(let error): failed[path] = error
        }
        finishedFileBytes += file.size
        doneBytes = finishedFileBytes
    }
}
