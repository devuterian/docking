import SwiftUI

/// 이메일 첫 글자를 넣은 동그라미.
struct AccountAvatar: View {
    let email: String?

    var body: some View {
        Text(verbatim: initial)
            .font(.title3.bold())
            .foregroundStyle(.white)
            .frame(width: 40, height: 40)
            .background(email == nil ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.tint), in: .circle)
            .accessibilityHidden(true)
    }

    private var initial: String {
        email?.first.map { String($0).uppercased() } ?? "?"
    }
}
