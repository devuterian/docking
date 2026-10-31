import Foundation

/// 집인지 밖인지. 판단할 근거가 없으면 unknown.
nonisolated enum HomeStatus: Equatable, Sendable {
    case home(reason: String)
    case away(reason: String)
    case unknown(reason: String)

    var isHome: Bool { if case .home = self { true } else { false } }
    var isAway: Bool { if case .away = self { true } else { false } }

    var reason: String {
        switch self {
        case .home(let reason), .away(let reason), .unknown(let reason): reason
        }
    }
}
