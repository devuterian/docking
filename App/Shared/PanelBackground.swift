import SwiftUI

/// 떠 있는 패널 배경. macOS 26부터는 알림처럼 Liquid Glass를 쓰고,
/// "투명도 줄이기"를 켰거나 그 전 버전이면 불투명에 가까운 배경을 쓴다.
struct PanelBackground: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if #available(macOS 26, *), !reduceTransparency {
            content.glassEffect(.regular, in: .rect(cornerRadius: Design.panelCornerRadius))
        } else {
            content
                .background(reduceTransparency ? AnyShapeStyle(.background) : AnyShapeStyle(.regularMaterial),
                            in: .rect(cornerRadius: Design.panelCornerRadius))
                .overlay {
                    RoundedRectangle(cornerRadius: Design.panelCornerRadius)
                        .strokeBorder(.separator, lineWidth: 0.5)
                }
        }
    }
}
