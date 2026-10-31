import SwiftUI

struct CopyingContent: View {
    let session: Session
    let progress: CopyProgress

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(progress.stopping ? "Stopping…" : (progress.isMove ? "Moving to \(progress.destinationName)…" : "Copying to \(progress.destinationName)…"))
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
        CopyStats(progress: progress)
        HStack {
            if progress.failedCount > 0 {
                Label("\(progress.failedCount) failed", systemImage: "exclamationmark.circle")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
            Spacer()
            Button("Hide", action: hide)
            Button("Stop", action: session.cancelUpload)
                .disabled(progress.stopping)
        }
    }

    private func hide() {
        session.panelVisible = false
    }
}
