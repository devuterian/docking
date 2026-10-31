import SwiftUI

/// 설정 맨 아래 작게 보이는 앱 이름과 버전.
struct AppVersionFooter: View {
    var body: some View {
        Section {
        } footer: {
            Text(verbatim: "Docking \(version)")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity)
        }
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
}
