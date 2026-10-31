import Foundation

/// 업로드 하나의 진행 상태. 파일마다 결과를 기록해서, 결과가 없는 파일은 "안 올라감"으로 센다.
nonisolated struct UploadProgress: Sendable {
    let summary: CardSummary
    /// 올리는 구글 계정 이메일.
    let account: String
    private(set) var uploaded: Set<String> = []
    private(set) var failed: [String: String] = [:]
    var started = Date.now
    var finished: Date?
    var stopping = false
    var end: UploadEnd?
    private(set) var meter = ThroughputMeter()

    init(summary: CardSummary, account: String) {
        self.summary = summary
        self.account = account
    }

    var totalFiles: Int { summary.newFiles.count }
    var doneFiles: Int { uploaded.count + failed.count }
    var uploadedFiles: Int { uploaded.count }
    private(set) var doneBytes: Int64 = 0
    private(set) var uploadedBytes: Int64 = 0

    /// 실패한 파일과, 끝났는데도 결과가 없는 파일.
    var failures: [FailedFile] {
        var list = failed.map { FailedFile(path: $0.key, error: $0.value) }
        if end != nil {
            let reason = switch end {
            case .stopped: String(localized: "Not uploaded because you stopped.")
            case .cardRemoved: String(localized: "Not uploaded because the card was removed.")
            default: String(localized: "gotohp didn’t report this file.")
            }
            list += summary.newFiles
                .filter { !uploaded.contains($0.url.path) && failed[$0.url.path] == nil }
                .map { FailedFile(path: $0.url.path, error: reason) }
        }
        return list.sorted { $0.path < $1.path }
    }

    var isEverythingUploaded: Bool { uploaded.count == totalFiles }

    var fraction: Double {
        let total = summary.newBytes
        return total > 0 ? min(1, Double(doneBytes) / Double(total)) : 0
    }

    var elapsed: TimeInterval { (finished ?? .now).timeIntervalSince(started) }

    var bytesPerSecond: Double? { meter.bytesPerSecond }

    var averageBytesPerSecond: Double? {
        elapsed > 0 && uploadedBytes > 0 ? Double(uploadedBytes) / elapsed : nil
    }

    /// 최근 속도로 남은 시간을 어림한다. 처음 몇 초는 불안정해서 숨긴다.
    var remaining: TimeInterval? {
        guard elapsed > 5, let rate = bytesPerSecond ?? averageBytesPerSecond, rate > 0 else { return nil }
        return Double(summary.newBytes - doneBytes) / rate
    }

    /// 파일 하나의 결과를 기록한다. 같은 파일이 두 번 와도 한 번만 센다. 새로 올라갔으면 true.
    @discardableResult
    mutating func record(path: String, size: Int64, error: String?) -> Bool {
        if uploaded.contains(path) { return false }
        if let error {
            guard failed[path] == nil else { return false }
            failed[path] = error
            doneBytes += size
        } else {
            if failed.removeValue(forKey: path) == nil { doneBytes += size }
            uploaded.insert(path)
            uploadedBytes += size
        }
        meter.record(totalBytes: doneBytes)
        return error == nil
    }
}
