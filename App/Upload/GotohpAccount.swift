import Foundation

nonisolated struct GotohpAccount: Hashable, Identifiable, Sendable {
    let email: String
    let isActive: Bool
    var id: String { email }

    /// `Gotohp.blockedAccountDomains`에 걸려서 Docking에서 쓰지 않는 계정.
    var isBlocked: Bool {
        Gotohp.blockedAccountDomains.contains { email.lowercased().hasSuffix($0) }
    }
}
