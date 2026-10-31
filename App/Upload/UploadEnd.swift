import Foundation

/// 업로드가 어떻게 끝났는지.
nonisolated enum UploadEnd: Sendable {
    /// gotohp가 모든 묶음을 끝까지 돌았다. 그래도 실패한 파일은 있을 수 있다.
    case completed
    /// 사용자가 멈췄다.
    case stopped
    /// 업로드 중에 카드가 빠졌다.
    case cardRemoved
    /// gotohp가 결과를 남기지 못하고 끝났다.
    case crashed
}
