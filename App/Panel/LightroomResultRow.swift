import SwiftUI

struct LightroomResultRow: View {
    let result: LightroomResult

    var body: some View {
        Label {
            Text(text)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(style)
        }
        .font(.callout)
    }

    private var text: String {
        switch result.state {
        case .queued:
            String(localized: "Lightroom: waiting until Lightroom opens")
        case .needsUser:
            String(localized: "Lightroom: the import window is open. Choose Add, then Import, so files stay where they are.")
        case .done, .timedOut:
            String(localized: "Lightroom: \(result.registered) of \(result.expected) added")
        }
    }

    private var symbol: String {
        switch result.state {
        case .queued: "clock"
        case .needsUser: "hand.point.up.left"
        default: result.isComplete ? "checkmark.circle" : "exclamationmark.circle"
        }
    }

    private var style: AnyShapeStyle {
        switch result.state {
        case .queued: AnyShapeStyle(.secondary)
        case .needsUser: AnyShapeStyle(.orange)
        default: result.isComplete ? AnyShapeStyle(.green) : AnyShapeStyle(.orange)
        }
    }
}
