import SwiftUI

struct FailedContent: View {
    let session: Session
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: Design.lineSpacing) {
            Text("Couldn’t finish")
                .font(.headline)
            Text(verbatim: message)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        HStack {
            CopyLogButton(session: session)
            Spacer()
            Button("Close", action: session.dismiss)
                .keyboardShortcut(.defaultAction)
        }
    }
}
