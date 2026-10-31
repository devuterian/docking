import CoreLocation
import SystemSettingsKit

/// 주변 Wi-Fi 이름을 읽으려면 위치 권한이 필요하다. 권한을 묻고, 거절됐으면 시스템 설정을 연다.
final class LocationPermission: NSObject, CLLocationManagerDelegate {
    static let shared = LocationPermission()
    private let manager = CLLocationManager()
    private var onChange: (() -> Void)?

    override init() {
        super.init()
        manager.delegate = self
    }

    var status: CLAuthorizationStatus { manager.authorizationStatus }
    var isAuthorized: Bool { status == .authorizedAlways || status == .authorized }

    func request(onChange: @escaping () -> Void) {
        self.onChange = onChange
        if status == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else if !isAuthorized {
            openSettings()
        }
    }

    func openSettings() {
        SystemSettings.open(.privacy(anchor: .privacyLocationServices))
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.onChange?() }
    }
}
