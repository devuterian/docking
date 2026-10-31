import SwiftUI

/// 지금 올릴 구글 계정. 이니셜 동그라미, 이메일, 계정 바꾸기 메뉴.
struct AccountRow: View {
    @Bindable var settings: AppSettings
    let session: Session

    var body: some View {
        HStack(spacing: Design.sectionSpacing) {
            AccountAvatar(email: isBlocked ? nil : email)
            VStack(alignment: .leading, spacing: 2) {
                if isBlocked {
                    Text("Choose an account")
                        .font(.headline)
                    Text("gotohp is signed in to an account Docking won’t use.")
                        .font(.callout)
                        .foregroundStyle(.orange)
                } else if let email {
                    Text(verbatim: email)
                        .font(.headline)
                    Text(settings.account.isEmpty ? "Signed in to gotohp" : "Chosen in Docking")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Text("No account signed in")
                        .font(.headline)
                    Text("Sign in with gotohp first.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if session.accounts.count > 1 || (isBlocked && !session.accounts.isEmpty) {
                Picker("Account", selection: $settings.account) {
                    Text("Use gotohp’s account").tag("")
                    Divider()
                    ForEach(session.accounts) { account in
                        Text(verbatim: account.email).tag(account.email)
                    }
                }
                .labelsHidden()
                .fixedSize()
            } else if Gotohp.executableURL != nil {
                Button("Open gotohp", action: openGotohp)
            }
        }
        .padding(.vertical, Design.lineSpacing)
        .task {
            await session.refreshAccounts()
        }
    }

    /// 설정에서 고른 게 없는데 gotohp 활성 계정이 막힌 계정일 때.
    private var isBlocked: Bool {
        settings.account.isEmpty && session.activeAccount?.isBlocked == true
    }

    private var email: String? {
        settings.account.isEmpty ? session.activeAccount?.email : settings.account
    }

    private func openGotohp() {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Gotohp.bundleID) else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: .init())
    }
}
