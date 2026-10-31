import Foundation
import Synchronization

/// 카드 하나를 처리하는 동안의 기록. 성공해도 남긴다.
/// 사람보다 에이전트가 읽기 좋게, 한 줄에 한 사건을 `시각 종류 내용` 형태로 쓴다.
nonisolated final class SessionLog: Sendable {
    let url: URL
    private let handle: Mutex<FileHandle?>

    init(cardName: String) {
        let stamp = Date.now.formatted(Date.VerbatimFormatStyle(
            format: "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits)_\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)",
            timeZone: .current, calendar: Calendar(identifier: .gregorian)))
        let safeName = cardName.replacing(/[^A-Za-z0-9_-]/, with: "_")
        url = AppPaths.sessionLogs.appending(path: "\(stamp)-\(safeName).log")
        FileManager.default.createFile(atPath: url.path, contents: nil)
        handle = Mutex(try? FileHandle(forWritingTo: url))
    }

    func write(_ kind: String, _ message: String) {
        // 사람이 보는 시각과 맞도록 현지 시간으로 쓴다. 맨 처음 줄에 시간대를 남긴다.
        let line = "\(Date.now.formatted(Self.timeStyle)) \(kind) \(message)\n"
        handle.withLock { try? $0?.write(contentsOf: Data(line.utf8)) }
    }

    private static let timeStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true, timeZone: .current).time(includingFractionalSeconds: true)

    func close() {
        handle.withLock { handle in
            try? handle?.close()
            handle = nil
        }
    }
}
