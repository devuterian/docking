import SwiftUI

/// 결과 화면에서 "집에서 업로드 예정", "집에서 NAS로 이동 예정"을 보여 준다.
struct PendingResultRow: View {
    let report: SessionReport

    var body: some View {
        if report.deferredUploads > 0 {
            Label("Google Photos: ^[\(report.deferredUploads) file](inflect: true) will upload when you’re home", systemImage: "house")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if report.stagedFolders > 0 {
            Label("^[\(report.stagedFolders) folder](inflect: true) will move to the NAS when you’re home", systemImage: "arrow.right.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
