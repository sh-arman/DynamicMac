import DesignSystem
import DropletKit
import SwiftUI
import UniformTypeIdentifiers

/// Lets the user drag Droplets into, out of and around the island. Every drag also has a button or an action.
public struct LayoutEditor: View {
    private let registry: DropletRegistry
    private let options: (String) -> (() -> Void)?
    @Environment(\.look) private var look
    @State private var isOverShelf = false
    /// The Droplet on the pointer.
    @State private var dragged: String?

    /// `options` gives the action that shows the settings of a Droplet, if it has any.
    public init(registry: DropletRegistry, options: @escaping (String) -> (() -> Void)? = { _ in nil }) {
        self.registry = registry
        self.options = options
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            group("Home", registry.widgets)
            group("Tabs", registry.pages)
            group("Buttons", registry.buttons)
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
            .onDrop(of: [.plainText], isTargeted: $isOverShelf) { _ in
                guard let dragged, registry.enabledIDs.contains(dragged) else { return false }
                registry.setEnabled(false, dragged)
                self.dragged = nil
                return true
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
            ForEach(droplets, id: \.info.id) {
                DropletTile(info: $0.info, registry: registry, showOptions: options($0.info.id), dragged: $dragged)
            }
        }
    }
}

private struct DropletTile: View {
    let info: DropletInfo
    let registry: DropletRegistry
    let showOptions: (() -> Void)?
    @Binding var dragged: String?
    /// The side where a drop would land.
    @State private var edge: HorizontalEdge?
    @State private var width: CGFloat = 0

    private var isOn: Bool { registry.enabledIDs.contains(info.id) }

    var body: some View {
        HStack(spacing: Spacing.hair) {
            Image(systemName: info.symbol).foregroundStyle(.tint).frame(width: 22)
            Text(info.name).font(.callout).lineLimit(1).padding(.leading, Spacing.tiny)
            Spacer(minLength: 0)
            if isOn {
                if let showOptions { IconButton("\(info.name) settings", symbol: "gearshape", action: showOptions) }
                if info.placement == .widget { widthMenu }
            }
            IconButton(
                isOn ? "Remove \(info.name)" : "Add \(info.name)",
                symbol: isOn ? "minus.circle.fill" : "plus.circle.fill"
            ) { registry.setEnabled(!isOn, info.id) }
        }
        .padding(.leading, Spacing.snug)
        .padding(.vertical, 5)
        .cardSurface(radius: Radius.control)
        .contentShape(.rect)
        .background {
            GeometryReader { proxy in
                Color.clear.onChange(of: proxy.size.width, initial: true) { width = $1 }
            }
        }
        .overlay(alignment: edge == .trailing ? .trailing : .leading) {
            if edge != nil {
                Capsule().fill(.tint).frame(width: 3).offset(x: edge == .trailing ? 4.5 : -4.5)
            }
        }
        .onDrag {
            dragged = info.id
            return NSItemProvider(object: info.id as NSString)
        } preview: {
            Label(info.name, systemImage: info.symbol).padding(Spacing.small)
        }
        .onDrop(
            of: [.plainText],
            delegate: TileDrop(
                id: info.id, isOn: isOn, width: width, registry: registry, dragged: $dragged, edge: $edge)
        )
        .help(info.summary)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(info.name)
        .accessibilityAction(named: "Move earlier") { registry.step(info.id, forward: false) }
        .accessibilityAction(named: "Move later") { registry.step(info.id, forward: true) }
    }

    private var widthMenu: some View {
        Menu {
            Picker(
                "Width",
                selection: Binding {
                    registry.columns[info.id] ?? 1
                } set: {
                    registry.setColumns($0, info.id)
                }
            ) {
                Text("Narrow").tag(1)
                Text("Wide").tag(2)
                Text("Full Width").tag(3)
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: "arrow.left.and.right").font(.control)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .foregroundStyle(.secondary)
        .frame(width: 28, height: 24)
        .help("Width of \(info.name)")
        .accessibilityLabel("Width of \(info.name)")
    }
}

/// Shows on which side a feature lands, and puts it there. Text dragged from elsewhere is refused.
private struct TileDrop: DropDelegate {
    let id: String
    let isOn: Bool
    let width: CGFloat
    let registry: DropletRegistry
    @Binding var dragged: String?
    @Binding var edge: HorizontalEdge?

    func validateDrop(info: DropInfo) -> Bool { dragged != nil }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        // macOS can call this once more after the drop.
        let isTarget = isOn && dragged != nil && dragged != id
        let side: HorizontalEdge? = isTarget ? (info.location.x > width / 2 ? .trailing : .leading) : nil
        if edge != side { edge = side }
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) { edge = nil }

    func performDrop(info: DropInfo) -> Bool {
        defer { (dragged, edge) = (nil, nil) }
        guard let dragged else { return false }
        if isOn {
            registry.move(dragged, beside: id, after: info.location.x > width / 2)
        } else {
            registry.setEnabled(false, dragged)
        }
        return true
    }
}
