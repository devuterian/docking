import SwiftUI

/// 카드를 넣었을 때. Google 포토 업로드와 복사할 곳을 고르고 시작한다.
struct PromptContent: View {
    let session: Session
    let summary: CardSummary

    var body: some View {
        Text("SD card inserted")
            .font(.headline)
        AwayNotice(session: session)
        VStack(alignment: .leading, spacing: Design.sectionSpacing) {
            UploadChoiceRow(session: session, summary: summary)
            CopyChoiceRow(session: session, summary: summary)
            if LightroomBridge.isInstalled {
                LightroomChoiceRow(session: session)
            }
        }
        HStack {
            Spacer()
            Button("Later", action: session.dismiss)
                .keyboardShortcut(.cancelAction)
            Button("Start", action: start)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!hasWork)
        }
    }

    private var hasWork: Bool {
        let upload = session.settings.uploadEnabled && !summary.newFiles.isEmpty
        let copy = session.settings.lastCopyDestination.map { !session.filesToCopy(summary, to: $0).isEmpty } ?? false
        return upload || copy
    }

    private func start() {
        session.confirm(summary)
    }
}
