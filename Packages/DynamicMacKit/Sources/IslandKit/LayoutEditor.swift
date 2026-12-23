import DesignSystem
import DropletKit
import SwiftUI

/// Lets the user drag Droplets into, out of and around the island. Every drag also has a button.
public struct LayoutEditor: View {
    private let registry: DropletRegistry
    @Environment(\.look) private var look
    @State private var isOverShelf = false

    public init(registry: DropletRegistry) {
        self.registry = registry
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            group("Home", registry.widgets)
            group("Tabs", registry.pages)
            VStack(alignment: .leading, spacing: Spacing.snug) {
                caption("Not in the island")
                if registry.unused.isEmpty {
                    Text("Drag a feature here to remove it")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 34)
                } else {
                    tiles(registry.unused)
                }
            }
            .padding(Spacing.small)
            .background {
                RoundedRectangle(cornerRadius: look.radius(Radius.card), style: .continuous)
                    .strokeBorder(
                        isOverShelf ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.2)),
                        style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            }
            .contentShape(.rect)
            .dropDestination(for: String.self) { ids, _ in
                let known = ids.filter(registry.enabledIDs.contains)
                for id in known { registry.setEnabled(false, id) }
                return !known.isEmpty
            } isTargeted: {
                isOverShelf = $0
            }
        }
        .animation(look.motion.quick, value: registry.order)
        .animation(look.motion.quick, value: registry.enabledIDs)
    }

    private func group(_ title: String, _ droplets: [any Droplet]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.snug) {
            caption(title)
            tiles(droplets)
        }
    }

    private func caption(_ title: String) -> some View {
        Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
    }

    private func tiles(_ droplets: [any Droplet]) -> some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.snug), count: 3), spacing: Spacing.snug
        ) {
            ForEach(droplets, id: \.info.id) { DropletTile(info: $0.info, registry: registry) }
        }
    }
}

private struct DropletTile: View {
    let info: DropletInfo
    let registry: DropletRegistry
    @State private var isTargeted = false

    private var isOn: Bool { registry.enabledIDs.contains(info.id) }
    private var isWide: Bool { registry.wideIDs.contains(info.id) }

    var body: some View {
        HStack(spacing: Spacing.hair) {
            Image(systemName: info.symbol).foregroundStyle(.tint).frame(width: 22)
            Text(info.name).font(.callout).lineLimit(1).padding(.leading, Spacing.tiny)
            Spacer(minLength: 0)
            if isOn, info.placement == .widget {
                IconButton(
                    isWide ? "Make \(info.name) narrow" : "Make \(info.name) wide",
                    symbol: isWide ? "arrow.right.and.line.vertical.and.arrow.left" : "arrow.left.and.right"
                ) { registry.setWide(!isWide, info.id) }
            }
            IconButton(
                isOn ? "Remove \(info.name)" : "Add \(info.name)",
                symbol: isOn ? "minus.circle.fill" : "plus.circle.fill"
            ) { registry.setEnabled(!isOn, info.id) }
        }
        .padding(.leading, Spacing.snug)
        .padding(.vertical, 5)
        .cardSurface(isHighlighted: isTargeted, radius: Radius.control)
        .contentShape(.rect)
        .draggable(info.id) {
            Label(info.name, systemImage: info.symbol).padding(Spacing.small)
        }
        .dropDestination(for: String.self) { ids, _ in
            guard let id = ids.first, registry.order.contains(id) else { return false }
            if isOn { registry.move(id, to: info.id) } else { registry.setEnabled(false, id) }
            return true
        } isTargeted: {
            isTargeted = $0
        }
        .help(info.summary)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(info.name)
    }
}
