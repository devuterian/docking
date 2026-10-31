import Foundation

/// 복사할 곳마다 최근 복사 속도를 기억한다. 테스트 파일을 쓰지 않고 예상 시간을 내려고 쓴다.
nonisolated struct SpeedHistory: Sendable {
    private var defaults: UserDefaults { .standard }
    private let key = "copySpeeds"

    func speed(for kind: CopyDestinationKind) -> Double? {
        let value = (defaults.dictionary(forKey: key)?[kind.rawValue] as? Double) ?? 0
        return value > 0 ? value : nil
    }

    /// 새 속도를 이전 값과 섞는다. 한 번 느렸다고 예상이 크게 흔들리지 않게 한다.
    func record(_ bytesPerSecond: Double, for kind: CopyDestinationKind) {
        guard bytesPerSecond > 0 else { return }
        var all = defaults.dictionary(forKey: key) ?? [:]
        let previous = all[kind.rawValue] as? Double
        all[kind.rawValue] = previous.map { $0 * 0.6 + bytesPerSecond * 0.4 } ?? bytesPerSecond
        defaults.set(all, forKey: key)
    }
}
