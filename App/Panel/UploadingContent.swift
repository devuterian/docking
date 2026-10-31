import SwiftUI

struct UploadingContent: View {
    let session: Session
    let progress: UploadProgress

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.headline)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Text(progress.fraction, format: .percent.precision(.fractionLength(0)))
                .font(Design.heroNumber)
                .contentTransition(.numericText(value: progress.fraction))
                .animation(Design.numberAnimation, value: progress.fraction)
        }
        ProgressView(value: progress.fraction)
            .animation(Design.numberAnimation, value: progress.fraction)
        UploadStats(progress: progress)
        SpeedLimitToggle(session: session)
        HStack {
            if progress.doneFiles > progress.uploadedFiles {
                Label("\(progress.doneFiles - progress.uploadedFiles) failed", systemImage: "exclamationmark.circle")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
            Spacer()
            Button("Hide", action: hide)
            Button("Stop", action: session.cancelUpload)
                .disabled(progress.stopping)
        }
    }

    private var title: LocalizedStringKey {
        progress.stopping ? "Stopping…" : "Uploading to \(progress.account)…"
    }

    private func hide() {
        session.panelVisible = false
    }
}
