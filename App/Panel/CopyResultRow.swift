import SwiftUI

struct CopyResultRow: View {
    let session: Session
    let progress: CopyProgress

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Label {
                Text(statsText)
                    .monospacedDigit()
            } icon: {
                Image(systemName: progress.isEverythingCopied ? "checkmark.circle" : "exclamationmark.circle")
                    .foregroundStyle(progress.isEverythingCopied ? AnyShapeStyle(.green) : AnyShapeStyle(.orange))
            }
            Spacer()
            Button("Show", action: reveal)
                .buttonStyle(.link)
        }
        .font(.callout)
    }

    private var statsText: String {
        var parts = [
            String(localized: "\(progress.destinationName): \(progress.savedFiles) of \(progress.totalFiles) copied"),
            Format.bytes(progress.doneBytes),
            Format.duration(progress.elapsed),
        ]
        if let average = progress.averageBytesPerSecond {
            parts.append(String(localized: "avg \(Format.speed(average))"))
        }
        return parts.joined(separator: " · ")
    }

    private func reveal() {
        session.reveal(progress.root)
    }
}
