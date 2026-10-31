import SwiftUI

/// 설정 탭 하나. 내용 높이만큼만 창을 차지하도록 스크롤을 끄고 세로 크기를 고정한다.
struct SettingsPane<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Form {
            content
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: Design.settingsWidth)
    }
}
