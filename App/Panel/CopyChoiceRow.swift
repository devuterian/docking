import SwiftUI

/// 묻기 화면의 복사할 곳 줄. 붙어 있는지, 남은 공간, 예상 시간을 같이 보여 준다.
struct CopyChoiceRow: View {
    let session: Session
    let summary: CardSummary

    var body: some View {
        VStack(alignment: .leading, spacing: Design.lineSpacing) {
            HStack {
                Label("Copy to", systemImage: "externaldrive")
                Spacer()
                Picker("Copy to", selection: destinationBinding) {
                    Text("Don’t copy").tag(CopyDestinationKind?.none)
                    Divider()
                    ForEach(session.copyTargets) { target in
                        Text(verbatim: target.name).tag(Optional(target.kind))
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            if session.copyDestinationSwitchedAway, let target = selectedTarget {
                Label("Away from home, so copying to \(target.name) instead of the NAS. It’s moved to the NAS when you’re back.",
                      systemImage: "arrow.triangle.swap")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let target = selectedTarget {
                Text(detail(for: target))
                    .font(.callout)
                    .foregroundStyle(target.canMount ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var destinationBinding: Binding<CopyDestinationKind?> {
        Binding(get: { session.settings.lastCopyDestination }, set: { session.setCopyDestination($0) })
    }

    private var selectedTarget: CopyTarget? {
        guard let kind = session.settings.lastCopyDestination else { return nil }
        return session.copyTargets.first { $0.kind == kind }
    }

    private func detail(for target: CopyTarget) -> String {
        let files = session.filesToCopy(summary, to: target.kind)
        guard !files.isEmpty else {
            if !summary.filesToCopy(to: target.destination).isEmpty {
                return String(localized: "Already on the NAS, so there’s nothing to copy here.")
            }
            guard let date = session.lastCopied(summary.allFiles, to: target.destination) else {
                return String(localized: "Everything is already copied here.")
            }
            let sameYear = Calendar.current.isDate(date, equalTo: .now, toGranularity: .year)
            let style: Date.FormatStyle = sameYear ? .dateTime.month().day().hour().minute()
                                                   : .dateTime.year().month().day().hour().minute()
            return String(localized: "Everything was copied here on \(date.formatted(style)).")
        }
        let bytes = files.reduce(0) { $0 + $1.size }
        var parts = [String(localized: "\(files.count) files"), Format.bytes(bytes)]
        if !target.isMounted {
            parts.append(target.canMount ? String(localized: "will connect") : String(localized: "not connected"))
        } else {
            if let seconds = target.estimatedSeconds { parts.append(String(localized: "about \(Format.duration(seconds))")) }
            if let free = target.freeBytes { parts.append(String(localized: "\(Format.bytes(free)) free")) }
        }
        return parts.joined(separator: " · ")
    }
}
