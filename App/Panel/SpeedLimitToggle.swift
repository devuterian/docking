import SwiftUI

/// Google 포토 업로드 속도 제한 체크박스. 묻기 화면과 업로드 중 화면에서 쓴다. 올리는 중에 바꿔도 바로 적용된다.
struct SpeedLimitToggle: View {
    let session: Session

    var body: some View {
        Toggle(isOn: Binding(get: { session.settings.limitUploadSpeed }, set: { session.setUploadSpeedLimited($0) })) {
            Text("Limit speed to \(Format.speed(session.settings.uploadSpeedLimitMB * 1_000_000))")
        }
        .toggleStyle(.checkbox)
        .disabled(!session.settings.proxy.trimmingCharacters(in: .whitespaces).isEmpty)
    }
}
