import AppKit

/// 고른 탭을 알려 주는 탭 컨트롤러. 다음에 열 때 같은 탭으로 연다.
final class RememberingTabViewController: NSTabViewController {
    var onSelect: ((Int) -> Void)?

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        onSelect?(selectedTabViewItemIndex)
    }
}
