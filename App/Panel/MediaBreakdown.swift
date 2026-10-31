import SwiftUI

/// 사진, RAW, 동영상이 각각 몇 개인지. 없는 종류는 뺀다.
struct MediaBreakdown: View {
    let summary: CardSummary

    var body: some View {
        HStack(spacing: Design.sectionSpacing) {
            if summary.photoCount > 0 {
                Label("^[\(summary.photoCount) photo](inflect: true)", systemImage: "photo")
            }
            if summary.rawCount > 0 {
                Label("\(summary.rawCount) RAW", systemImage: "camera.aperture")
            }
            if summary.videoCount > 0 {
                Label("^[\(summary.videoCount) video](inflect: true)", systemImage: "video")
            }
            if summary.otherCount > 0 {
                Label("^[\(summary.otherCount) other file](inflect: true)", systemImage: "doc")
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .monospacedDigit()
    }
}
