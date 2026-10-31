import Foundation

/// 복사할 곳 세 개. 순서가 묻기 화면의 메뉴 순서다.
nonisolated enum CopyDestinationKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case nas, drive2, drive
    var id: Self { self }
}
