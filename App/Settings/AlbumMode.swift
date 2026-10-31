import Foundation

nonisolated enum AlbumMode: String, CaseIterable, Identifiable, Sendable {
    case none, auto, custom
    var id: Self { self }
}
