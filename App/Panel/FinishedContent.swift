import SwiftUI

struct FinishedContent: View {
    let session: Session
    let report: SessionReport

    var body: some View {
        let failures = report.failures
        Text(title)
            .font(.headline)
        VStack(alignment: .leading, spacing: Design.lineSpacing) {
            if let upload = report.upload {
                UploadResultRow(progress: upload)
            }
            if let copy = report.copy {
                CopyResultRow(session: session, progress: copy)
            }
            PendingResultRow(report: report)
            if let lightroom = report.lightroom {
                LightroomResultRow(result: lightroom)
            }
            if let copyError = report.copyError {
                Label {
                    Text(verbatim: copyError)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(.orange)
                }
                .font(.callout)
            }
        }
        if !failures.isEmpty {
            FailureList(failures: failures)
        }
        let blocker = formatBlocker
        if report.isEverythingDone, let blocker {
            FormatBlockerRow(blocker: blocker)
        }
        HStack {
            if !report.isEverythingDone {
                CopyLogButton(session: session)
            }
            Spacer()
            if session.presentCard != nil {
                if report.isEverythingDone {
                    FormatCardButton(session: session, blocker: blocker)
                }
                Button("Eject Card", action: session.ejectCard)
            }
            Button("Close", action: session.dismiss)
                .keyboardShortcut(.defaultAction)
        }
    }

    private var formatBlocker: String? {
        guard session.presentCard != nil, let summary = session.lastSummary else { return nil }
        return session.cleanupBlocker(for: summary.allFiles)
    }

    /// "모두 완료"는 넘긴 파일이 전부 처리됐을 때만 쓴다.
    private var title: LocalizedStringKey {
        switch report.end {
        case .stopped: "Stopped"
        case .cardRemoved: "The card was removed partway"
        case .crashed: "gotohp stopped partway"
        default:
            if report.lightroom?.state == .needsUser { "Check Lightroom" }
            else if report.isEverythingDone { "All done" }
            else if report.copyError != nil && report.failures.isEmpty { "Copy failed" }
            else { "\(report.failures.count) files need attention" }
        }
    }
}
