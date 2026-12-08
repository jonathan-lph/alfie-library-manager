import MediaCatalogueKit
import SwiftUI

/// A side panel's title row with the collapse button that closes it (A7).
struct PanelHeader<Actions: View>: View {
    let title: String
    let subtitle: String
    let close: () -> Void
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .accessibilityIdentifier("panel-title")
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            actions
            IconButton(.panelRightClose, label: "Close Panel", size: .medium, action: close)
                .accessibilityIdentifier("panel-close")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
