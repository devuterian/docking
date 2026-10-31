import Foundation

/// 최근 몇 초 동안 처리한 바이트로 속도를 잰다. 파일 단위로만 보고가 와서 값이 계단식으로 바뀐다.
nonisolated struct ThroughputMeter: Equatable, Sendable {
    private struct Sample: Equatable {
        let time: Date
        let bytes: Int64
    }

    private let window: TimeInterval
    private var samples: [Sample]

    init(start: Date = .now, window: TimeInterval = 15) {
        self.window = window
        samples = [Sample(time: start, bytes: 0)]
    }

    mutating func record(totalBytes: Int64, at time: Date = .now) {
        samples.append(Sample(time: time, bytes: totalBytes))
        let cutoff = time.addingTimeInterval(-window)
        // 창 밖 표본은 버리되, 기준점 하나는 남긴다.
        while samples.count > 2, samples[1].time < cutoff {
            samples.removeFirst()
        }
    }

    /// 초당 바이트. 표본이 모자라면 nil.
    var bytesPerSecond: Double? {
        guard let first = samples.first, let last = samples.last, last.bytes > first.bytes else { return nil }
        let elapsed = last.time.timeIntervalSince(first.time)
        guard elapsed > 0.5 else { return nil }
        return Double(last.bytes - first.bytes) / elapsed
    }
}
