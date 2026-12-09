import MediaCatalogueKit
import SwiftUI

struct GroupHeading: View {
    @Environment(AppModel.self) private var model
    let title: String
    let itemIDs: [UUID]
    @State private var isHovered = false

    var body: some View {
        SectionHeading(title: title) {
            IconButton(.listPlus, label: "Add group to queue", size: .small, action: addToQueue)
                .opacity(isHovered ? 1 : 0)
                .allowsHitTesting(isHovered)
                .accessibilityIdentifier("group-queue-\(title)")
        }
        .contentShape(Rectangle())
        .trackingHover($isHovered)
        .accessibilityElement(children: .contain)
        // The button is drawn only on hover; VoiceOver reaches it here.
        .accessibilityAction(named: "Add group to queue", addToQueue)
        .accessibilityIdentifier("group-\(title)")
    }

    private func addToQueue() {
        model.addToQueue(model.items(withIDs: itemIDs))
    }
}
