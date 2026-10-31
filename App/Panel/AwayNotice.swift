import SwiftUI

/// 밖일 때 묻기 화면 위쪽에 보여 준다.
struct AwayNotice: View {
    let session: Session

    var body: some View {
        if session.homeStatus.isAway {
            Label {
                Text("Away from home · \(session.homeStatus.reason)")
            } icon: {
                Image(systemName: "location.slash")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }
}
