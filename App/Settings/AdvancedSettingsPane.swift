import SwiftUI

struct AdvancedSettingsPane: View {
    @Bindable var settings: AppSettings
    @State private var confirmingDelete = false
    @State private var deleteConfirmed = false

    var body: some View {
        SettingsPane {
            Section("Choosing files") {
                Toggle("Upload again even if already uploaded", isOn: $settings.force)
                Toggle("Include files that aren’t photos or videos", isOn: $settings.disableFilter)
                TextField("Skip folders", text: $settings.exclude, prompt: Text(verbatim: "@eaDir, .Trashes"))
                Toggle("Take the date from the file name", isOn: $settings.dateFromFilename)
            }

            Section {
                Toggle("Delete from the card after uploading", isOn: $settings.deleteAfter)
                    .onChange(of: settings.deleteAfter) { _, enabled in
                        askBeforeDeleting(enabled)
                    }
            } header: {
                Text("Card")
            } footer: {
                Text("Leave this off until the photos are in Lightroom.")
                    .foregroundStyle(settings.deleteAfter ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            }

            Section("Live Photos") {
                Toggle("Pair photos with their videos", isOn: $settings.pairLivePhotos)
                Group {
                    Toggle("Upload unpaired files too", isOn: $settings.uploadIncompleteLivePhotos)
                    Toggle("Add videos to photos already uploaded", isOn: $settings.updateExistingToLive)
                    Toggle("Pair by file name", isOn: $settings.ignoreAppleMetadata)
                }
                .disabled(!settings.pairLivePhotos)
            }

            Section {
                TextField("Proxy", text: $settings.proxy, prompt: Text(verbatim: "socks5://127.0.0.1:1080"))
                Picker("Log detail", selection: $settings.logLevel) {
                    Text("Everything").tag(LogLevel.debug)
                    Text("Normal").tag(LogLevel.info)
                    Text("Warnings and errors").tag(LogLevel.warn)
                    Text("Errors only").tag(LogLevel.error)
                }
                Picker("Keep logs up to", selection: $settings.logRetentionMB) {
                    ForEach(LogStore.retentionChoices, id: \.self) { megabytes in
                        Text(Format.bytes(Int64(megabytes) * 1_000_000)).tag(megabytes)
                    }
                }
                LabeledContent("Logs") {
                    Button("Show in Finder", action: openLogs)
                }
            } header: {
                Text("Connection and logs")
            } footer: {
                Text("Every card gets its own log, even when nothing fails. When the limit is reached, the oldest logs are deleted.")
                    .foregroundStyle(.secondary)
            }
        }
        .confirmationDialog("Delete files from the card after uploading?", isPresented: $confirmingDelete) {
            Button("Delete After Uploading", role: .destructive, action: confirmDelete)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Each file is removed from the SD card as soon as it’s in Google Photos. You won’t be able to import it into Lightroom from the card.")
        }
    }

    /// 켜려고 하면 일단 되돌리고 확인부터 받는다.
    private func askBeforeDeleting(_ enabled: Bool) {
        guard enabled, !deleteConfirmed else {
            if !enabled { deleteConfirmed = false }
            return
        }
        settings.deleteAfter = false
        confirmingDelete = true
    }

    private func confirmDelete() {
        deleteConfirmed = true
        settings.deleteAfter = true
    }

    private func openLogs() {
        NSWorkspace.shared.open(AppPaths.logs)
    }
}
