import SwiftUI

struct WorkingContent: View {
    let message: String
    /// 있으면 중지 버튼을 보여 준다. NAS 연결처럼 오래 걸릴 수 있는 단계에서 빠져나갈 길.
    var onStop: (() -> Void)?

    var body: some View {
        HStack(spacing: Design.sectionSpacing) {
            ProgressView()
                .controlSize(.small)
            Text(verbatim: message)
                .font(.callout)
            Spacer()
            if let onStop {
                Button("Stop", action: onStop)
            }
        }
    }
}
