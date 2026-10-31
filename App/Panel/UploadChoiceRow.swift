import SwiftUI

/// 묻기 화면의 Google 포토 업로드 줄.
struct UploadChoiceRow: View {
    let session: Session
    let summary: CardSummary

    var body: some View {
        VStack(alignment: .leading, spacing: Design.lineSpacing) {
            Toggle(isOn: uploadBinding) {
                Label("Upload to Google Photos", systemImage: "icloud.and.arrow.up")
            }
            .toggleStyle(.checkbox)
            if session.homeStatus.isAway && session.settings.deferUploadsWhenAway && session.settings.uploadEnabled {
                VStack(alignment: .leading, spacing: 4) {
                    Picker("When", selection: modeBinding) {
                        Text("JPG now").tag(AwayUploadMode.photosOnly)
                        Text("All now").tag(AwayUploadMode.all)
                        Text("At home").tag(AwayUploadMode.atHome)
                            .selectionDisabled(session.settings.lastCopyDestination == nil)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    Text(modeHint)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, 22)
            }
            if session.settings.uploadEnabled {
                SpeedLimitToggle(session: session)
                    .padding(.leading, 22)
            }
            Group {
                if summary.newFiles.isEmpty {
                    Text("Everything on this card is already uploaded.")
                } else {
                    Text("^[\(summary.newFiles.count) new file](inflect: true) · \(Format.bytes(summary.newBytes))")
                    MediaBreakdown(summary: summary)
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .padding(.leading, 22)
        }
    }

    /// 복사 위치가 없으면 집에서 올릴 복사본이 없으니 "집에서"는 고를 수 없다.
    private var modeBinding: Binding<AwayUploadMode> {
        Binding(get: {
            session.awayUploadMode == .atHome && session.settings.lastCopyDestination == nil ? .all : session.awayUploadMode
        }, set: { session.awayUploadMode = $0 })
    }

    private var modeHint: LocalizedStringKey {
        let hasCopy = session.settings.lastCopyDestination != nil
        switch modeBinding.wrappedValue {
        case .photosOnly:
            return hasCopy
                ? "Recommended on slow connections. RAW files and videos are uploaded from the copy when you’re home."
                : "Recommended on slow connections. RAW files and videos stay on the card until you upload them."
        case .all:
            return "Uploads everything now, including RAW files and videos."
        case .atHome:
            return "Uploads everything from the copy when you’re home."
        }
    }

    private var uploadBinding: Binding<Bool> {
        Binding(get: { session.settings.uploadEnabled }, set: { session.setUploadEnabled($0) })
    }
}
