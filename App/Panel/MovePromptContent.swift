import SwiftUI

/// 집에 왔을 때 로컬 드라이브에 받아 둔 폴더를 NAS로 옮길지 묻는다.
struct MovePromptContent: View {
    let session: Session
    let folders: [StagedFolder]

    var body: some View {
        VStack(alignment: .leading, spacing: Design.lineSpacing) {
            Text("Move to NAS")
                .font(.headline)
            Text("Move ^[\(folders.count) folder](inflect: true) from \(volumeNames) to \(session.settings.destination(.nas).volumeName)?")
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
            Text(folders.map(\.relative).formatted(.list(type: .and)))
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(3)
            if session.lightroomRunning {
                Label("Lightroom quits while the catalog is updated, then opens again.", systemImage: "camera.aperture")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        HStack {
            Spacer()
            Button("Later", action: session.snoozeMove)
                .keyboardShortcut(.cancelAction)
            Button("Move", action: move)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
        }
    }

    private var volumeNames: String {
        Array(Set(folders.map(\.volumeName))).sorted().formatted(.list(type: .and))
    }

    private func move() {
        session.confirmMove(folders)
    }
}
