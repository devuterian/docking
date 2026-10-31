import SwiftUI

struct CleanupFinishedContent: View {
    let session: Session
    let report: CleanupReport

    var body: some View {
        Text(title)
            .font(.headline)
        VStack(alignment: .leading, spacing: Design.lineSpacing) {
            if report.mode == .cameraFilesOnly && report.deleted > 0 {
                Label("^[\(report.deleted) file](inflect: true) deleted", systemImage: "checkmark.circle")
                    .font(.callout)
            }
            if report.error == nil || report.mode == .cameraFilesOnly {
                Label("Card name: \(report.cardName)", systemImage: "sdcard")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if let error = report.error {
                Label {
                    Text(verbatim: error)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(.orange)
                }
                .font(.callout)
            }
        }
        if !report.failures.isEmpty {
            FailureList(failures: report.failures)
        }
        HStack {
            if !report.isEverythingDone {
                CopyLogButton(session: session)
            }
            Spacer()
            if session.presentCard != nil || session.cleanedCardURL != nil {
                Button("Eject Card", action: session.ejectCard)
            }
            Button("Close", action: session.dismiss)
                .keyboardShortcut(.defaultAction)
        }
    }

    private var title: LocalizedStringKey {
        switch report.mode {
        case .format: report.error == nil ? "Format complete" : "Format failed"
        case .cameraFilesOnly:
            if !report.failures.isEmpty { "\(report.failures.count) files couldn’t be deleted" }
            else { "Camera files deleted" }
        }
    }
}
