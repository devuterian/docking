import SwiftUI

struct CopySettingsPane: View {
    @Bindable var settings: AppSettings

    var body: some View {
        SettingsPane {
            Section {
                ForEach(CopyDestinationKind.allCases) { kind in
                    DestinationRow(settings: settings, kind: kind)
                }
                TextField("NAS address", text: nasAddress, prompt: Text(verbatim: "smb://user@nas.local/photo"))
            } header: {
                Text("Copy locations")
            } footer: {
                Text("Files go into year and date folders by capture date, like 2026/2026-10-14. With a NAS address, the NAS connects automatically.")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Verify each copy", isOn: $settings.verifyCopies)
            } footer: {
                Text(settings.verifyCopies
                     ? "Each copy is read back and compared with the original using xxHash."
                     : "Copies aren’t checked. This is faster, but damaged copies won’t be caught.")
                    .foregroundStyle(settings.verifyCopies ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
            }
        }
    }

    /// NAS SMB 주소. 비우면 자동으로 붙이지 않는다.
    private var nasAddress: Binding<String> {
        Binding {
            settings.destination(.nas).mountURL ?? ""
        } set: { text in
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            var nas = settings.destination(.nas)
            nas.mountURL = trimmed.isEmpty ? nil : trimmed
            settings.destinations[.nas] = nas
        }
    }
}
