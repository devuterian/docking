import AppKit
import SwiftUI

/// 화면 오른쪽 위에 뜨는 작은 패널. 포커스를 뺏지 않는다.
final class PanelController {
    private let panel: NSPanel

    init(session: Session) {
        let panel = KeyablePanel(contentRect: NSRect(x: 0, y: 0, width: Design.panelWidth, height: 160),
                                 styleMask: [.nonactivatingPanel, .borderless],
                                 backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        self.panel = panel

        let root = PanelView(session: session) { [weak panel] size in
            guard let panel else { return }
            PanelController.place(panel, size: size, anchorToScreen: !panel.isVisible)
        }
        let host = NSHostingView(rootView: root)
        host.sizingOptions = [.intrinsicContentSize]
        panel.contentView = host
    }

    func show() {
        if !panel.isVisible, let host = panel.contentView {
            host.layoutSubtreeIfNeeded()
            Self.place(panel, size: host.intrinsicContentSize, anchorToScreen: true)
        }
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
    }

    /// 위쪽 오른쪽 모서리를 고정한 채로 크기를 맞춘다. 처음 띄울 때는 주 화면 오른쪽 위에 붙인다.
    private static func place(_ panel: NSPanel, size: CGSize, anchorToScreen: Bool) {
        guard size.width > 0, size.height > 0 else { return }
        let top: Double
        let right: Double
        if anchorToScreen {
            // 알림처럼 메뉴바가 있는 주 화면에 띄운다.
            guard let screen = NSScreen.screens.first else { return }
            top = screen.visibleFrame.maxY - Design.panelScreenInset
            right = screen.visibleFrame.maxX - Design.panelScreenInset
        } else {
            top = panel.frame.maxY
            right = panel.frame.maxX
        }
        panel.setFrame(NSRect(x: right - size.width, y: top - size.height, width: size.width, height: size.height), display: true)
    }
}
