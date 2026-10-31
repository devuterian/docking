import SwiftUI

struct NetworkSettingsPane: View {
    @Bindable var settings: AppSettings
    let session: Session
    @State private var networksText = ""
    @State private var locationAuthorized = LocationPermission.shared.isAuthorized

    var body: some View {
        SettingsPane {
            Section {
                LabeledContent("Right now") {
                    HStack {
                        Text(statusText)
                            .foregroundStyle(session.homeStatus.isHome ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                        Button("Check Again", action: session.recheckHome)
                    }
                }
                TextField("Home Wi-Fi", text: $networksText, prompt: Text(verbatim: "MyHomeWiFi, MyHomeWiFi_5G"))
                    .onSubmit(saveNetworks)
                    .onChange(of: networksText) { _, _ in saveNetworks() }
                LabeledContent("Location access") {
                    HStack {
                        Label(locationAuthorized ? "Allowed" : "Not allowed", systemImage: locationAuthorized ? "circle.fill" : "circle")
                            .foregroundStyle(locationAuthorized ? AnyShapeStyle(.green) : AnyShapeStyle(.orange))
                        if !locationAuthorized {
                            Button("Allow…", action: requestLocation)
                        }
                    }
                }
                Toggle("Use Tailscale when Wi-Fi names aren’t available", isOn: $settings.useTailscaleFallback)
            } header: {
                Text("Home")
            } footer: {
                Text("If any of these Wi-Fi networks is nearby, Docking treats this Mac as home. macOS only shows Wi-Fi names to apps with location access.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Upload to Google Photos later when away", isOn: $settings.deferUploadsWhenAway)
                Toggle("Move drive copies to the NAS when home", isOn: $settings.moveToNASAtHome)
                LabeledContent("Waiting") {
                    Text("^[\(session.deferredCount) upload](inflect: true) · ^[\(session.stagedCount) folder](inflect: true)")
                        .monospacedDigit()
                }
            } header: {
                Text("Away from home")
            } footer: {
                Text("Away from home, cards are copied to a local drive. When you’re back, the photos are uploaded and the folders are moved to the NAS, and Lightroom is updated to the new location.")
                    .foregroundStyle(.secondary)
            }
        }
        .task {
            networksText = settings.homeNetworks.joined(separator: ", ")
        }
    }

    private var statusText: String {
        switch session.homeStatus {
        case .home(let reason): String(localized: "Home · \(reason)")
        case .away(let reason): String(localized: "Away · \(reason)")
        case .unknown(let reason): reason.isEmpty ? String(localized: "Checking…") : reason
        }
    }

    private func saveNetworks() {
        settings.homeNetworks = networksText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private func requestLocation() {
        LocationPermission.shared.request {
            locationAuthorized = LocationPermission.shared.isAuthorized
            session.recheckHome()
        }
    }
}
