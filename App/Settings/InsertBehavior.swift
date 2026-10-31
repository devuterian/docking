import Foundation

nonisolated enum InsertBehavior: String, CaseIterable, Identifiable, Sendable {
    case ask, start
    var id: Self { self }
}
