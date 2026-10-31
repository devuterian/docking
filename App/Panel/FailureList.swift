import SwiftUI

struct FailureList: View {
    let failures: [FailedFile]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Design.lineSpacing) {
                ForEach(failures) { failure in
                    VStack(alignment: .leading) {
                        Text(verbatim: failure.name)
                            .font(.callout)
                        if !failure.error.isEmpty {
                            Text(verbatim: failure.error)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: Design.failureListMaxHeight)
    }
}
