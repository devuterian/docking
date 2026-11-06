import Foundation
import Network

/// 집인지 판단한다. 근처 Wi-Fi 목록에 집 Wi-Fi가 보이면 집. Wi-Fi 이름을 못 읽으면 Tailscale로 NAS에 내부 주소로 붙어 있는지,
/// 아니면 NAS의 공인 주소가 이 Mac의 공인 주소와 같은지 본다.
/// 네트워크가 바뀔 때만 다시 확인한다. 상시 스캔은 하지 않는다.
final class HomeDetector {
    private let monitor = NWPathMonitor()
    private var onChange: ((HomeStatus) -> Void)?
    private var debounce: Task<Void, Never>?
    private let settings: AppSettings

    init(settings: AppSettings) {
        self.settings = settings
    }

    func start(onChange: @escaping (HomeStatus) -> Void) {
        self.onChange = onChange
        monitor.pathUpdateHandler = { [weak self] _ in
            Task { @MainActor in self?.scheduleCheck() }
        }
        monitor.start(queue: DispatchQueue(label: "com.marierie.docking.oss.network"))
        scheduleCheck()
    }

    /// 네트워크가 바뀌면 잠깐 기다렸다가 확인한다. 연결이 자리 잡을 시간을 준다.
    func scheduleCheck(after delay: Duration = .seconds(5)) {
        debounce?.cancel()
        debounce = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            let status = await check()
            onChange?(status)
        }
    }

    func check() async -> HomeStatus {
        // 테스트용: 밖이나 집인 척한다.
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--pretend-away") { return .away(reason: "test") }
        if arguments.contains("--pretend-home") { return .home(reason: "test") }
        let homeNames = Set(settings.homeNetworks)
        // 위치 권한이 없으면 이름이 안 보이니 스캔해도 소용없다.
        let wifi = await WiFiScanner.snapshot(scanIfEmpty: LocationPermission.shared.isAuthorized)
        if !homeNames.isEmpty, let seen = wifi.nearby.intersection(homeNames).first {
            return .home(reason: String(localized: "Wi-Fi \(seen) is nearby"))
        }
        // Wi-Fi 이름이 하나라도 보였는데 집 Wi-Fi가 없으면 밖이다.
        if !wifi.nearby.isEmpty {
            return .away(reason: String(localized: "Home Wi-Fi isn’t nearby"))
        }
        // Wi-Fi가 꺼졌거나 이름을 못 읽으면(위치 권한 없음) Tailscale로 본다.
        if settings.useTailscaleFallback, let host = settings.nasHost,
           let address = await TailscaleProbe.directAddress(toHost: host) {
            if TailscaleProbe.isPrivate(address) {
                return .home(reason: String(localized: "Connected directly to \(host) on the local network"))
            }
            if TailscaleProbe.isSameNetwork(peer: address, publicAddress: await TailscaleProbe.publicAddress()) {
                return .home(reason: String(localized: "\(host) is behind the same router as this Mac"))
            }
            return .away(reason: String(localized: "\(host) is reached over the internet"))
        }
        if wifi.isPoweredOn && !LocationPermission.shared.isAuthorized {
            return .unknown(reason: String(localized: "Location access is needed to see Wi-Fi names"))
        }
        return .unknown(reason: String(localized: "Couldn’t tell where this Mac is"))
    }
}
