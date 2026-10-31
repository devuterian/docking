import SwiftUI

/// 포맷하기 전 마지막 확인. 카메라 파일 말고 다른 파일이 있으면 무엇인지 보여 주고, 카메라 파일만 지우는 쪽을 기본으로 한다.
struct CleanupPromptContent: View {
    let session: Session
    let check: CardCheck
    @State private var mode: CardCleanupMode
    @State private var confirming = false

    init(session: Session, check: CardCheck) {
        self.session = session
        self.check = check
        _mode = State(initialValue: check.hasOtherFiles ? .cameraFilesOnly : .format)
    }

    var body: some View {
        Text(check.canClean ? "Format Card" : "Can’t Format Card")
            .font(.headline)
        VStack(alignment: .leading, spacing: Design.lineSpacing) {
            if check.canClean {
                Label("^[\(check.verified.count) file](inflect: true) checked · \(Format.bytes(check.verifiedBytes))", systemImage: "checkmark.circle")
                    .font(.callout)
                Text("Every file has a copy and is in Google Photos.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(check.blockers, id: \.self) { blocker in
                    Label {
                        Text(verbatim: blocker)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.circle")
                            .foregroundStyle(.orange)
                    }
                    .font(.callout)
                }
                Text("Finish uploading and copying, then try again.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        if check.canClean && check.hasOtherFiles {
            otherFiles
        }
        if check.canClean && check.card.name != check.newName {
            Text("The card will be named \(check.newName).")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        HStack {
            Spacer()
            Button("Cancel", action: session.dismiss)
                .keyboardShortcut(.cancelAction)
            if check.canClean {
                Button(mode == .format ? "Format…" : "Delete…", role: .destructive) { confirming = true }
            }
        }
        .alert(alertTitle, isPresented: $confirming) {
            Button(mode == .format ? "Format" : "Delete", role: .destructive) {
                session.confirmCleanup(check, mode: mode)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(alertMessage)
        }
    }

    private var otherFiles: some View {
        VStack(alignment: .leading, spacing: Design.lineSpacing) {
            Text("Other files on this card")
                .font(.subheadline.weight(.semibold))
            ForEach(check.extras) { extra in
                HStack {
                    if extra.isNintendo {
                        Label("Nintendo Switch data", systemImage: "gamecontroller")
                    } else {
                        Label {
                            Text(verbatim: extra.name)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        } icon: {
                            Image(systemName: "folder")
                        }
                    }
                    Spacer()
                    Text(Format.bytes(extra.bytes))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .font(.callout)
            }
            if !check.leftovers.isEmpty {
                HStack {
                    Label("^[\(check.leftovers.count) other file](inflect: true) in camera folders", systemImage: "doc")
                    Spacer()
                    Text(Format.bytes(check.leftoverBytes))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .font(.callout)
            }
            Picker("Erase", selection: $mode) {
                Text("Delete camera files only").tag(CardCleanupMode.cameraFilesOnly)
                Text("Format entire card").tag(CardCleanupMode.format)
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            .padding(.top, Design.lineSpacing)
            Text(mode == .format ? "Other files are erased too." : "Other files stay on the card.")
                .font(.caption)
                .foregroundStyle(mode == .format ? .orange : .secondary)
        }
    }

    private var alertTitle: LocalizedStringKey {
        mode == .format ? "Format the card?" : "Delete ^[\(check.verified.count) camera file](inflect: true)?"
    }

    private var alertMessage: LocalizedStringKey {
        switch mode {
        case .format where check.hasOtherFiles:
            "Files other than camera files are erased too. This can’t be undone."
        case .format:
            "Every file on the card is erased. This can’t be undone."
        case .cameraFilesOnly:
            "SD cards have no Trash, so this can’t be undone. Other files stay on the card."
        }
    }
}
