import SwiftUI

struct GooglePhotosSettingsPane: View {
    @Bindable var settings: AppSettings
    let session: Session

    var body: some View {
        SettingsPane {
            Section {
                AccountRow(settings: settings, session: session)
            }

            Section {
                Picker("Quality", selection: $settings.saver) {
                    Text("Original").tag(false)
                    Text("Storage saver").tag(true)
                }
                .pickerStyle(.segmented)
                Toggle("Use Google storage", isOn: $settings.useQuota)
            } footer: {
                Text(settings.useQuota
                     ? "Uploads count against your Google storage."
                     : "Uploads don’t use your Google storage, even in original quality.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Album", selection: $settings.albumMode) {
                    Text("Don’t add to an album").tag(AlbumMode.none)
                    Text("One album per folder").tag(AlbumMode.auto)
                    Text("Put everything in one album").tag(AlbumMode.custom)
                }
                if settings.albumMode == .custom {
                    TextField("Album name", text: $settings.albumName, prompt: Text("e.g. SD card"))
                }
            }

            Section {
                LabeledContent("Files at a time") {
                    HStack {
                        Text(settings.threads, format: .number)
                            .monospacedDigit()
                        Stepper("Files at a time", value: $settings.threads, in: 1...16)
                            .labelsHidden()
                    }
                }
            } footer: {
                Text("More is faster on a good connection. On slow Wi-Fi, 2 or 3 works better.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Limit upload speed", isOn: $settings.limitUploadSpeed)
                LabeledContent("Speed limit") {
                    HStack {
                        Text(Format.speed(settings.uploadSpeedLimitMB * 1_000_000))
                            .monospacedDigit()
                        Stepper("Speed limit", value: $settings.uploadSpeedLimitMB, in: 0.5...50, step: 0.5)
                            .labelsHidden()
                    }
                }
                .disabled(!settings.limitUploadSpeed)
            } footer: {
                Text("Leaves room for other apps on slow Wi-Fi. You can also turn this on or off while uploading. Not available when a proxy is set.")
                    .foregroundStyle(.secondary)
            }
            .onChange(of: settings.limitUploadSpeed) { _, _ in session.applyUploadSpeedLimit() }
            .onChange(of: settings.uploadSpeedLimitMB) { _, _ in session.applyUploadSpeedLimit() }
        }
    }
}
