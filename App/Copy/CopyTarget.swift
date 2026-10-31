import Foundation

/// 묻기 화면에 보여 줄, 지금 시점의 복사할 곳 상태.
nonisolated struct CopyTarget: Identifiable, Sendable {
    let kind: CopyDestinationKind
    let destination: CopyDestination
    let isMounted: Bool
    let freeBytes: Int64?
    /// 지난번 복사 속도로 어림한 걸리는 시간.
    let estimatedSeconds: TimeInterval?

    var id: CopyDestinationKind { kind }
    var name: String { destination.volumeName }
    /// 안 붙어 있어도 SMB 주소가 있으면 붙여 볼 수 있다.
    var canMount: Bool { isMounted || destination.mountURL != nil }

    static func resolve(_ kind: CopyDestinationKind, _ destination: CopyDestination, bytes: Int64, speeds: SpeedHistory) -> CopyTarget {
        // 볼륨 목록 조회는 가볍다. 남은 공간도 붙어 있을 때만 읽는다.
        let volume = destination.mountedVolume
        let free = volume.flatMap(CopyDestination.freeBytes(on:))
        let estimate = speeds.speed(for: kind).map { Double(bytes) / $0 }
        return CopyTarget(kind: kind, destination: destination, isMounted: volume != nil, freeBytes: free, estimatedSeconds: estimate)
    }
}
