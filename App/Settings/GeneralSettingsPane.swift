import SwiftUI

struct GeneralSettingsPane: View {
    @Bindable var settings: AppSettings
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var language = AppLanguage.current
    @State private var loginError: String?

    var body: some View {
        SettingsPane {
            Section {
                Picker("When a card is inserted", selection: $settings.insertBehavior) {
                    Text("Ask before uploading").tag(InsertBehavior.ask)
                    Text("Upload right away").tag(InsertBehavior.start)
                }
                .pickerStyle(.radioGroup)
            } footer: {
                Text("Docking only reacts to cards in the Mac’s built-in SD card slot.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Open Docking at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        updateLoginItem(enabled)
                    }
            } footer: {
                if let loginError {
                    Text(verbatim: loginError)
                        .foregroundStyle(.red)
                }
            }

            Section {
                Picker("Language", selection: $language) {
                    Text("Same as Mac").tag(AppLanguage.system)
                    Text(verbatim: "한국어").tag(AppLanguage.korean)
                    Text(verbatim: "English").tag(AppLanguage.english)
                }
                .onChange(of: language) { _, value in
                    value.apply()
                }
            } footer: {
                if language != AppLanguage.launched {
                    HStack {
                        Text("The new language shows up after a restart.")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Restart", action: AppLanguage.relaunch)
                    }
                }
            }

            AppVersionFooter()
        }
    }

    private func updateLoginItem(_ enabled: Bool) {
        do {
            try LoginItem.setEnabled(enabled)
            loginError = nil
        } catch {
            loginError = error.localizedDescription
            launchAtLogin = LoginItem.isEnabled
        }
    }
}
