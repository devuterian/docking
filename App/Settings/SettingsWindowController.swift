import AppKit
import SwiftUI

/// Safari나 Finder 설정처럼 위쪽 툴바에 탭이 있는 설정 창. 탭마다 창 높이가 내용에 맞춰진다.
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let settings: AppSettings
    private let session: Session
    private var window: NSWindow?
    private var tabs: NSTabViewController?
    private static let selectedTabKey = "settingsSelectedTab"

    init(settings: AppSettings, session: Session) {
        self.settings = settings
        self.session = session
    }

    func show() {
        if window == nil { makeWindow() }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() {
        let tabs = RememberingTabViewController()
        tabs.tabStyle = .toolbar
        tabs.canPropagateSelectedChildViewControllerTitle = true
        tabs.addTabViewItem(item(String(localized: "General"), symbol: "gearshape", GeneralSettingsPane(settings: settings)))
        tabs.addTabViewItem(item(String(localized: "Google Photos"), symbol: "photo.on.rectangle.angled", GooglePhotosSettingsPane(settings: settings, session: session)))
        tabs.addTabViewItem(item(String(localized: "Copy"), symbol: "externaldrive", CopySettingsPane(settings: settings)))
        tabs.addTabViewItem(item(String(localized: "Lightroom"), symbol: "camera.aperture", LightroomSettingsPane(settings: settings)))
        tabs.addTabViewItem(item(String(localized: "Network"), symbol: "wifi", NetworkSettingsPane(settings: settings, session: session)))
        tabs.addTabViewItem(item(String(localized: "Advanced"), symbol: "slider.horizontal.3", AdvancedSettingsPane(settings: settings)))
        let saved = UserDefaults.standard.integer(forKey: Self.selectedTabKey)
        tabs.selectedTabViewItemIndex = min(max(saved, 0), tabs.tabViewItems.count - 1)
        tabs.onSelect = { index in UserDefaults.standard.set(index, forKey: Self.selectedTabKey) }

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("DockingSettings")
        self.tabs = tabs
        self.window = window
    }

    private func item(_ label: String, symbol: String, _ view: some View) -> NSTabViewItem {
        let host = NSHostingController(rootView: view)
        host.sizingOptions = [.preferredContentSize]
        host.title = label
        let item = NSTabViewItem(viewController: host)
        item.label = label
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        return item
    }
}
