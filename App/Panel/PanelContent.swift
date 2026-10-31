import SwiftUI

/// 단계마다 바뀌는 패널 본문.
struct PanelContent: View {
    let session: Session

    var body: some View {
        VStack(alignment: .leading, spacing: Design.sectionSpacing) {
            switch session.phase {
            case .idle:
                IdleContent()
            case .scanning:
                WorkingContent(message: String(localized: "Looking through the card…"))
            case .working(let message):
                WorkingContent(message: message, onStop: session.cancelUpload)
            case .prompt(let summary):
                PromptContent(session: session, summary: summary)
            case .nothingNew(let summary):
                NothingNewContent(session: session, summary: summary)
            case .uploading(let progress):
                UploadingContent(session: session, progress: progress)
            case .copying(let progress):
                CopyingContent(session: session, progress: progress)
            case .finished(let report):
                FinishedContent(session: session, report: report)
            case .failed(let message):
                FailedContent(session: session, message: message)
            case .movePrompt(let folders):
                MovePromptContent(session: session, folders: folders)
            case .moveFinished(let report):
                MoveFinishedContent(session: session, report: report)
            case .cleanupPrompt(let check):
                CleanupPromptContent(session: session, check: check)
            case .cleanupFinished(let report):
                CleanupFinishedContent(session: session, report: report)
            }
        }
        .transition(.opacity)
    }
}
