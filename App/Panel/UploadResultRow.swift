import SwiftUI

struct UploadResultRow: View {
    let progress: UploadProgress

    var body: some View {
        Label {
            Text(statsText)
                .monospacedDigit()
        } icon: {
            Image(systemName: progress.isEverythingUploaded ? "checkmark.icloud" : "exclamationmark.icloud")
                .foregroundStyle(progress.isEverythingUploaded ? AnyShapeStyle(.green) : AnyShapeStyle(.orange))
        }
        .font(.callout)
    }

    private var statsText: String {
        var parts = [
            String(localized: "Google Photos: \(progress.uploadedFiles) of \(progress.totalFiles) uploaded"),
            Format.bytes(progress.uploadedBytes),
            Format.duration(progress.elapsed),
        ]
        if let average = progress.averageBytesPerSecond {
            parts.append(String(localized: "avg \(Format.speed(average))"))
        }
        return parts.joined(separator: " · ")
    }
}
