import AppKit
import SwiftUI

/// 복사 위치 하나. 볼륨 이름, 경로, 연결 상태, 폴더 바꾸기.
struct DestinationRow: View {
    @Bindable var settings: AppSettings
    let kind: CopyDestinationKind

    var body: some View {
        let destination = settings.destination(kind)
        let mounted = destination.mountedVolume != nil
        HStack(spacing: Design.sectionSpacing) {
            Image(systemName: kind == .nas ? "server.rack" : "externaldrive")
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: destination.volumeName)
                    .font(.headline)
                Text(verbatim: destination.root().path)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Label(statusText(mounted: mounted, destination: destination),
                      systemImage: mounted ? "circle.fill" : "circle")
                    .font(.caption)
                    .foregroundStyle(mounted ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
            }
            Spacer()
            Button("Change…", action: choose)
        }
        .padding(.vertical, 2)
    }

    private func statusText(mounted: Bool, destination: CopyDestination) -> LocalizedStringKey {
        if mounted { return "Connected" }
        return destination.mountURL == nil ? "Not connected" : "Not connected · connects automatically"
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "Choose")
        panel.directoryURL = settings.destination(kind).root()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let picked = CopyDestination.from(folder: url, mountURL: settings.destination(kind).mountURL) else {
            NSSound.beep()
            return
        }
        settings.destinations[kind] = picked
    }
}
