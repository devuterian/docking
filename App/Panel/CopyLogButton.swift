import SwiftUI

/// 실패했을 때 세션 로그를 에이전트에게 넘기기 좋은 형태로 클립보드에 넣는 버튼. 누르면 잠깐 "복사됨"으로 바뀐다.
struct CopyLogButton: View {
    let session: Session
    @State private var copied = false

    var body: some View {
        Button(action: copy) {
            Label(copied ? "Copied" : "Copy Log", systemImage: copied ? "checkmark" : "doc.on.doc")
                .contentTransition(.symbolEffect(.replace))
        }
        .disabled(session.lastLogURL == nil)
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }

    private func copy() {
        session.copyLastLog()
        copied = true
    }
}
