import SwiftUI

/// 패널과 설정 창이 함께 쓰는 크기, 간격, 모서리, 움직임 값. 4pt 격자를 따른다.
enum Design {
    static let panelWidth = 344.0
    static let panelPadding = 16.0
    static let panelCornerRadius = 18.0
    static let panelScreenInset = 12.0
    static let sectionSpacing = 12.0
    static let lineSpacing = 4.0
    static let failureListMaxHeight = 96.0

    static let settingsWidth = 600.0
    static let settingsHeight = 560.0

    /// 단계가 바뀔 때. 동작 줄이기를 켰으면 짧은 페이드로 바꾼다.
    static func phaseAnimation(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.18) : .smooth(duration: 0.32)
    }

    /// 숫자가 바뀔 때.
    static let numberAnimation = Animation.snappy(duration: 0.3)

    /// 진행률 같은 큰 숫자.
    static let heroNumber = Font.system(.title, design: .rounded).bold().monospacedDigit()
}
