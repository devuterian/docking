import ServiceManagement

/// 로그인할 때 열기. 처음 실행할 때 한 번만 켜 두고, 그다음부터는 설정을 따른다.
enum LoginItem {
    private static let configuredKey = "loginItemConfigured"

    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    static func enableOnFirstLaunch() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: configuredKey) else { return }
        do {
            try setEnabled(true)
            defaults.set(true, forKey: configuredKey)
        } catch {
            Log.write("login item register failed: \(error.localizedDescription)")
        }
    }
}
