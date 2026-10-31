import AppKit

/// 버튼을 누를 수 있게 키 윈도가 될 수는 있지만, 앱을 앞으로 끌어오지는 않는 패널.
final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
