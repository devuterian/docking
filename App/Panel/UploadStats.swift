import SwiftUI

/// 개수, 용량, 속도, 남은 시간. 시간은 파일이 끝나지 않아도 1초마다 갱신한다.
struct UploadStats: View {
    let progress: UploadProgress

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(alignment: .leading, spacing: Design.lineSpacing) {
                Text("\(progress.doneFiles) of \(progress.totalFiles) · \(Format.bytes(progress.doneBytes)) of \(Format.bytes(progress.summary.newBytes))")
                HStack {
                    Label(speedText, systemImage: "arrow.up")
                    Spacer()
                    Text(remainingText)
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
