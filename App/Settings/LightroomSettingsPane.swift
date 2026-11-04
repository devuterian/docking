import SwiftUI

struct LightroomSettingsPane: View {
    @Bindable var settings: AppSettings
    @State private var pluginCurrent = LightroomBridge.isPluginCurrent
    @State private var showsCardDialog = LightroomBridge.showsImportDialogForCards
    @State private var waiting = LightroomBridge.waitingJobCount

    var body: some View {
        SettingsPane {
            Section {
                Toggle("Add copied photos to Lightroom Classic", isOn: $settings.lightroomEnabled)
            } footer: {
                Text("Photos are added where they were copied, without moving them. RAW and JPEG files with the same name are added as one photo.")
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("Docking plug-in") {
                    HStack {
                        Label(pluginCurrent ? "Installed" : "Not installed", systemImage: pluginCurrent ? "circle.fill" : "circle")
                            .foregroundStyle(pluginCurrent ? AnyShapeStyle(.green) : AnyShapeStyle(.orange))
                        Button(pluginCurrent ? "Reinstall" : "Install", action: install)
                    }
                }
                if waiting > 0 {
                    LabeledContent("Waiting") {
                        Text("^[\(waiting) job](inflect: true)")
                    }
                }
            } header: {
                Text("Plug-in")
            } footer: {
                Text("After installing, restart Lightroom Classic once so it loads the plug-in.")
                    .foregroundStyle(.secondary)
            }

            Section {
                TextField("Command", text: $settings.lightroomAlertCommand, prompt: Text("e.g. ~/bin/notify.sh"))
                    .font(.body.monospaced())
            } header: {
                Text("Alert when an import fails")
            } footer: {
                Text("Docking tries waiting imports again when a drive is connected. If photos still aren’t added, it runs this command once. The title and message are in $DOCKING_ALERT_TITLE and $DOCKING_ALERT_MESSAGE. Leave it empty to turn off alerts.")
                    .foregroundStyle(.secondary)
            }

            if showsCardDialog {
                Section {
                    Label("Lightroom also opens its import window when a card is inserted.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                } footer: {
                    Text("In Lightroom Classic, open Settings > General and turn off “Show import dialog when a memory card is detected”.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .task {
            refresh()
        }
    }

    private func install() {
        LightroomBridge.installPlugin(evenIfRunning: true)
        refresh()
    }

    private func refresh() {
        pluginCurrent = LightroomBridge.isPluginCurrent
        showsCardDialog = LightroomBridge.showsImportDialogForCards
        waiting = LightroomBridge.waitingJobCount
    }
}
