import CoreWLAN
import Foundation

/// 맥이 이미 받아 둔 주변 Wi-Fi 이름을 읽는다. 위치 권한이 있을 때만 이름이 보이고, 그때만 직접 스캔한다.
/// 스캔은 몇 초 걸리고 전력을 쓰니 백그라운드에서 한다.
nonisolated enum WiFiScanner {
    struct Snapshot: Sendable {
        let isPoweredOn: Bool
        let nearby: Set<String>
    }

    @concurrent
    static func snapshot(scanIfEmpty: Bool) async -> Snapshot {
        guard let interface = CWWiFiClient.shared().interface() else {
            return Snapshot(isPoweredOn: false, nearby: [])
        }
        let powered = interface.powerOn()
        var names = Set((interface.cachedScanResults() ?? []).compactMap(\.ssid))
        if names.isEmpty && scanIfEmpty && powered {
            names = Set(((try? interface.scanForNetworks(withName: nil)) ?? []).compactMap(\.ssid))
        }
        if let current = interface.ssid() { names.insert(current) }
        return Snapshot(isPoweredOn: powered, nearby: names)
    }
}
