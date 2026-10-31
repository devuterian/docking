import SwiftUI

struct NothingNewContent: View {
    let session: Session
    let summary: CardSummary

    var body: some View {
        let blocker = session.cleanupBlocker(for: summary.allFiles)
        VStack(alignment: .leading, spacing: Design.lineSpacing) {
            Text("Nothing new on this card")
                .font(.headline)
            Text("Google Photos already has ^[\(summary.knownCount) file](inflect: true) from this card.")
                .font(.body)
                .foregroundStyle(.secondary)
            if let blocker {
                FormatBlockerRow(blocker: blocker)
            }
        }
        HStack {
            Spacer()
            FormatCardButton(session: session, blocker: blocker)
            Button("Eject Card", action: session.ejectCard)
            Button("Close", action: session.dismiss)
                .keyboardShortcut(.defaultAction)
        }
    }
}
