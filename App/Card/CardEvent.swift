import Foundation

nonisolated enum CardEvent: Sendable {
    case inserted(CardVolume)
    case removed(URL)
    /// 새 경로가 카드가 아니면 `nil`.
    case renamed(from: URL, to: CardVolume?)
}
