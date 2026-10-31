import Foundation

nonisolated enum LogLevel: String, CaseIterable, Identifiable, Comparable, Sendable {
    case debug, info, warn, error
    var id: Self { self }

    /// slog가 찍는 `level=` 값. `WARN`, `WARNING` 둘 다 받는다.
    init?(logValue: String) {
        let lowered = logValue.lowercased()
        self.init(rawValue: lowered == "warning" ? "warn" : lowered)
    }

    private var order: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    static func < (lhs: LogLevel, rhs: LogLevel) -> Bool { lhs.order < rhs.order }
}
