import DesignSystem
import DropletKit
import SwiftUI

/// The title of a card. With an action, an arrow at the right leads to the app behind the card.
struct WidgetHeader: View {
    let info: DropletInfo
    var open: (title: String, run: () -> Void)?

    var body: some View {
        HStack(spacing: Spacing.snug) {
            Image(systemName: info.symbol).font(.badge).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(info.name).font(.cardTitle).lineLimit(1)
            Spacer(minLength: 0)
            if let open {
                Button(action: open.run) {
                    Image(systemName: "chevron.right").font(.badge).foregroundStyle(.secondary)
                        .frame(width: 24, height: 18).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help(open.title)
                .accessibilityLabel(open.title)
            }
        }
        .frame(height: 18)
    }
}
