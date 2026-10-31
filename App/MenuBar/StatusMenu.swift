import AppKit
import Observation

/// 메뉴바 아이콘과 메뉴. 업로드 중이면 진행률을 아이콘 옆에 보여 준다.
final class StatusMenu: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let session: Session
    private lazy var settingsWindow = SettingsWindowController(settings: session.settings, session: session)

    init(session: Session) {
        self.session = session
        super.init()
        if let button = item.button {
            let image = NSImage(systemSymbolName: "sdcard", accessibilityDescription: "Docking")
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageLeading
        }
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        observeProgress()
    }

    func openSettings() {
        settingsWindow.show()
    }

    /// `@Observable`은 바뀔 때 한 번만 알려 주므로 매번 다시 등록한다.
    private func observeProgress() {
        withObservationTracking {
            updateTitle(session.phase)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeProgress() }
        }
    }

    private func updateTitle(_ phase: SessionPhase) {
        guard let button = item.button else { return }
        button.title = switch phase {
        case .uploading(let progress): " " + progress.fraction.formatted(.percent.precision(.fractionLength(0)))
        case .copying(let progress): " " + progress.fraction.formatted(.percent.precision(.fractionLength(0)))
        default: ""
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let status = NSMenuItem(title: statusText(), action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())

        if session.isBusy, !session.panelVisible {
            menu.addItem(action(String(localized: "Show Progress"), #selector(showPanel), key: "p"))
        }
        if session.presentCard != nil && !session.isBusy {
            menu.addItem(action(String(localized: "Upload This Card"), #selector(uploadNow), key: "u"))
            menu.addItem(action(String(localized: "Eject Card"), #selector(eject), key: "e"))
        }
        let home = NSMenuItem(title: homeText(), action: nil, keyEquivalent: "")
        home.isEnabled = false
        menu.addItem(home)
        if session.deferredCount > 0 && !session.isBusy {
            menu.addItem(action(String(localized: "Upload Waiting Files Now"), #selector(uploadDeferred)))
        }
        if session.stagedCount > 0 && !session.isBusy {
            menu.addItem(action(String(localized: "Move Drive Copies to NAS…"), #selector(movePrompt)))
        }
        menu.addItem(.separator())
        if session.lastLogURL != nil {
            menu.addItem(action(String(localized: "Copy Last Log"), #selector(copyLog)))
        }
        menu.addItem(action(String(localized: "Open Logs Folder"), #selector(openLogs)))
        menu.addItem(.separator())
        menu.addItem(action(String(localized: "About Docking"), #selector(about)))
        menu.addItem(action(String(localized: "Settings…"), #selector(showSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(action(String(localized: "Quit Docking"), #selector(quit), key: "q"))
    }

    private func statusText() -> String {
        switch session.phase {
        case .uploading(let progress):
            String(localized: "Uploading \(progress.doneFiles) of \(progress.totalFiles)")
        case .copying(let progress):
            String(localized: "Copying \(progress.doneFiles) of \(progress.totalFiles)")
        case .scanning:
            String(localized: "Looking through the card…")
        default:
            if let card = session.presentCard {
                String(localized: "SD card: \(card.name)")
            } else {
                String(localized: "No SD card")
            }
        }
    }

    private func homeText() -> String {
        var text = switch session.homeStatus {
        case .home: String(localized: "Network: Home")
        case .away: String(localized: "Network: Away")
        case .unknown: String(localized: "Network: Unknown")
        }
        if session.deferredCount + session.stagedCount > 0 {
            text += " · " + String(localized: "^[\(session.deferredCount) upload](inflect: true), ^[\(session.stagedCount) folder](inflect: true) waiting")
        }
        return text
    }

    @objc private func uploadDeferred() { Task { await session.runDeferredUploads() } }
    @objc private func movePrompt() { session.showMovePrompt() }

    private func action(_ title: String, _ selector: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func showPanel() { session.panelVisible = true }
    @objc private func uploadNow() { session.checkPresentCard() }
    @objc private func eject() { session.ejectCard() }
    @objc private func openLogs() { session.openLogs() }
    @objc private func copyLog() { session.copyLastLog() }
    @objc private func showSettings() { openSettings() }

    @objc private func about() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
