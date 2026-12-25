import DesignSystem
import DropletKit
import SwiftUI

/// The title of a card. With an action, an arrow at the right leads to the app behind the card.
struct WidgetHeader<Accessory: View>: View {
    private let info: DropletInfo
    private let open: (title: String, run: () -> Void)?
    private let accessory: Accessory

    init(
        info: DropletInfo, open: (title: String, run: () -> Void)? = nil,
        @ViewBuilder accessory: () -> Accessory = { EmptyView() }
    ) {
        self.info = info
        self.open = open
        self.accessory = accessory()
    }

    var body: some View {
        HStack(spacing: Spacing.snug) {
            Image(systemName: info.symbol).font(.badge).foregroundStyle(.secondary).accessibilityHidden(true)
            // The symbol says it too, and a shortened name would only be dots.
            ViewThatFits(in: .horizontal) {
                Text(info.name).font(.cardTitle).lineLimit(1).fixedSize()
                Color.clear.frame(width: 0, height: 0).accessibilityLabel(info.name)
            }
            .layoutPriority(2)
            Spacer(minLength: 0)
            accessory.layoutPriority(1)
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
