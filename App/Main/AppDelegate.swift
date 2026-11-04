import AppKit

@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let session = Session()
    private var watcher: CardWatcher?
    private var panel: PanelController?
    private var statusMenu: StatusMenu?
    private var lightroomObserver: NSObjectProtocol?
    private var lightroomQuitObserver: NSObjectProtocol?
    private let lightroomRetry = LightroomRetry()

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let panel = PanelController(session: session)
        self.panel = panel
        let statusMenu = StatusMenu(session: session)
        self.statusMenu = statusMenu
        session.onPanelVisibilityChange = { visible in
            visible ? panel.show() : panel.hide()
        }
        watcher = CardWatcher { [session] event in
            switch event {
            case .inserted(let card): session.cardInserted(card)
            case .removed(let url): session.cardRemoved(at: url)
            case .renamed(let old, let card): session.cardRenamed(from: old, to: card)
            }
        }

        // 실행할 때 이미 꽂혀 있던 카드는 묻지 않고 메뉴에만 띄워 둔다.
        if let card = CardWatcher.currentCards().first {
            session.cardPresentAtLaunch(card)
        }
        LoginItem.enableOnFirstLaunch()
        // 라이트룸이 있으면 플러그인을 최신으로 맞춰 둔다. 라이트룸이 켜지면 대기 중인 작업을 처리하게 한다.
        LightroomBridge.cleanUpOldJobs()
        session.redirectStagedToNAS()
        if LightroomBridge.isInstalled && !LightroomBridge.isPluginCurrent {
            // 라이트룸이 켜져 있으면 꺼질 때 설치한다.
            LightroomBridge.installPlugin()
        }
        lightroomQuitObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [session] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard app?.bundleIdentifier == LightroomBridge.bundleID else { return }
            MainActor.assumeIsolated { session.lightroomTerminated() }
        }
        lightroomObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [session] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard app?.bundleIdentifier == LightroomBridge.bundleID else { return }
            MainActor.assumeIsolated { session.lightroomLaunched() }
        }
        if LightroomBridge.isRunning { session.lightroomLaunched() }
        Task { [session] in await session.refreshAccounts() }
        session.startHomeDetection()
        Task { await LogStore.prune(maxMB: AppSettings.shared.logRetentionMB) }

        // 테스트용 실행 인자.
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--open-settings") {
            statusMenu.openSettings()
        }
        if arguments.contains("--check-card"), let card = CardWatcher.currentCards().first {
            session.cardInserted(card)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        session.prepareForQuit()
    }

    /// Finder나 Spotlight로 다시 열면 패널을 보여 준다. 메뉴바 아이콘이 가려져 있을 때를 위한 길이다.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        session.reopen()
        return false
    }
}
