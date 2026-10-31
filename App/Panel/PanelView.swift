import SwiftUI

struct PanelView: View {
    let session: Session
    let onSizeChange: (CGSize) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Design.sectionSpacing) {
            PanelHeader(session: session)
            PanelContent(session: session)
        }
        .padding(Design.panelPadding)
        .frame(width: Design.panelWidth, alignment: .leading)
        .modifier(PanelBackground())
        .animation(Design.phaseAnimation(reduceMotion: reduceMotion), value: session.phase.step)
        .onGeometryChange(for: CGSize.self) { proxy in
            proxy.size
        } action: { size in
            onSizeChange(size)
        }
    }
}
