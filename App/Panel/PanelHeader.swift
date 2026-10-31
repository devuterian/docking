import SwiftUI

/// 카드 이름과 지금 상태를 나타내는 아이콘, 닫기 버튼.
struct PanelHeader: View {
    let session: Session

    var body: some View {
        HStack {
            Label {
                Text(verbatim: session.presentCard?.name ?? "Docking")
                    .lineLimit(1)
            } icon: {
                Image(systemName: symbol)
                    .foregroundStyle(symbolStyle)
                    .contentTransition(.symbolEffect(.replace))
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            Spacer()

            Button(closeTitle, systemImage: "xmark", action: session.dismiss)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .focusable(false)
                .help(closeTitle)
        }
    }

    private var closeTitle: LocalizedStringKey {
        session.isBusy ? "Hide (upload keeps going)" : "Close"
    }

    private var symbol: String {
        switch session.phase {
        case .uploading: "icloud.and.arrow.up"
        case .copying: "externaldrive"
        case .finished(let report) where report.isEverythingDone: "checkmark.circle.fill"
        case .finished(let report) where report.end == .stopped: "stop.circle"
        case .finished: "exclamationmark.circle.fill"
        case .failed: "exclamationmark.triangle.fill"
        default: "sdcard"
        }
    }

    private var symbolStyle: AnyShapeStyle {
        switch session.phase {
        case .finished(let report) where report.isEverythingDone: AnyShapeStyle(.green)
        case .finished(let report) where report.end != .stopped: AnyShapeStyle(.orange)
        case .failed: AnyShapeStyle(.orange)
        default: AnyShapeStyle(.secondary)
        }
    }
}
