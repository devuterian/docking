import SwiftUI

/// 묻기 화면의 라이트룸 등록 줄. 복사할 곳을 골라야 쓸 수 있다.
struct LightroomChoiceRow: View {
    let session: Session

    var body: some View {
        VStack(alignment: .leading, spacing: Design.lineSpacing) {
            Toggle(isOn: lightroomBinding) {
                Label("Add to Lightroom Classic", systemImage: "camera.aperture")
            }
            .toggleStyle(.checkbox)
            .disabled(session.settings.lastCopyDestination == nil)
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.leading, 22)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var lightroomBinding: Binding<Bool> {
        Binding(get: { session.settings.lightroomEnabled && session.settings.lastCopyDestination != nil },
                set: { session.setLightroomEnabled($0) })
    }

    private var detail: String {
        if session.settings.lastCopyDestination == nil {
            return String(localized: "Choose a copy location to add photos to Lightroom.")
        }
        return session.lightroomRunning
            ? String(localized: "Copied photos are added in place. RAW+JPEG pairs stay together.")
            : String(localized: "Lightroom isn’t open. Photos are added the next time it opens.")
    }
}
