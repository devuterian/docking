import SwiftUI

/// 결과 화면의 "포맷" 버튼. 업로드나 복사가 덜 된 파일이 있으면 막는다.
struct FormatCardButton: View {
    let session: Session
    let blocker: String?

    var body: some View {
        Button("Format…", action: session.prepareCleanup)
            .disabled(blocker != nil)
            .help(blocker ?? String(localized: "Erase the card after checking every copy"))
    }
}

/// 포맷할 수 없는 이유 한 줄.
struct FormatBlockerRow: View {
    let blocker: String

    var body: some View {
        Label("Can’t format yet: \(blocker)", systemImage: "info.circle")
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
