import SwiftUI

struct MoveFinishedContent: View {
    let session: Session
    let report: MoveReport

    var body: some View {
        Text(title)
            .font(.headline)
        VStack(alignment: .leading, spacing: Design.lineSpacing) {
            if let error = report.error {
                Text(verbatim: error)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !report.moved.isEmpty {
                Label("Moved: \(report.moved.formatted(.list(type: .and)))", systemImage: "checkmark.circle")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(report.skipped, id: \.folder) { item in
                Label {
                    Text("\(item.folder): \(item.reason)")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(.orange)
                }
                .font(.callout)
            }
            if let progress = report.progress, !progress.failures.isEmpty {
                FailureList(failures: progress.failures)
            }
        }
        HStack {
            if !report.isEverythingDone {
                CopyLogButton(session: session)
            }
            Spacer()
            Button("Close", action: session.dismiss)
                .keyboardShortcut(.defaultAction)
        }
    }

    private var title: LocalizedStringKey {
        if report.error != nil { return "Move failed" }
        return report.isEverythingDone ? "Moved to NAS" : "Some folders need attention"
    }
}
