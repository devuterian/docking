import SwiftUI

/// 복사 개수, 용량, 속도, 남은 시간, 지금 검증 중인 파일.
struct CopyStats: View {
    let progress: CopyProgress

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(alignment: .leading, spacing: Design.lineSpacing) {
                Text("\(progress.doneFiles) of \(progress.totalFiles) · \(Format.bytes(progress.doneBytes)) of \(Format.bytes(progress.totalBytes))")
                HStack {
                    Label(speedText, systemImage: "arrow.down")
                    Spacer()
                    Text(remainingText)
                }
                if let name = progress.verifyingName {
                    Label("Verifying \(name)", systemImage: "checkmark.shield")
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
    }

    private var speedText: String {
        progress.bytesPerSecond.map(Format.speed) ?? String(localized: "Measuring speed…")
    }

    private var remainingText: String {
        progress.remaining.map { String(localized: "About \(Format.duration($0)) left") } ?? ""
    }
}
