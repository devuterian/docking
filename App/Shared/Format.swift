import Foundation

/// 패널에 보이는 용량, 속도, 시간 문자열.
nonisolated enum Format {
    static func bytes(_ value: Int64) -> String {
        value.formatted(.byteCount(style: .file))
    }

    static func speed(_ bytesPerSecond: Double) -> String {
        let amount = Int64(bytesPerSecond).formatted(.byteCount(style: .file))
        return String(localized: "\(amount)/s", comment: "Transfer speed, e.g. 24 MB/s")
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let units: Set<Duration.UnitsFormatStyle.Unit> = seconds >= 3600 ? [.hours, .minutes] : [.minutes, .seconds]
        return Duration.seconds(max(1, seconds.rounded()))
            .formatted(.units(allowed: units, width: .abbreviated, maximumUnitCount: 2))
    }
}
