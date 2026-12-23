import DesignSystem
import DropletKit
import SwiftUI
import UniformTypeIdentifiers

/// A drawing of the open island whose places can be filled, moved and cleared, and a list of everything else.
/// Every drag also has a menu or a button.
public struct LayoutEditor: View {
    private let registry: DropletRegistry
    private let rows: Int
    private let options: (String) -> (() -> Void)?
    @Environment(\.look) private var look
    /// The Droplet on the pointer.
    @State private var dragged: String?
    @State private var isOverShelf = false
    @State private var isOverEnd = false

    /// `options` gives the action that shows the settings of a Droplet, if it has any.
    public init(
        registry: DropletRegistry, rows: Int, options: @escaping (String) -> (() -> Void)? = { _ in nil }
    ) {
        self.registry = registry
        self.rows = rows
        self.options = options
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            // First, so that it is in view when the drawing is taller than the window.
            shelf
            island
        }
        .animation(look.motion.quick, value: registry.order)
        .animation(look.motion.quick, value: registry.enabledIDs)
        .animation(look.motion.quick, value: registry.columns)
    }

    // MARK: The island

    private var island: some View {
        VStack(spacing: Spacing.small) {
            HStack(spacing: Spacing.snug) {
                strip("Tabs", registry.pages)
                Spacer(minLength: Spacing.large)
                strip("Buttons", registry.buttons)
            }
            WidgetGrid(spacing: Spacing.snug, unit: 34) {
                ForEach(registry.widgets, id: \.info.id) { droplet in
                    place(droplet)
                        .layoutValue(key: WidgetGrid.Size.self, value: registry.card(for: droplet, rows: rows))
                }
            }
            addPlace
        }
        .padding(Spacing.medium)
        .background(.black, in: .rect(cornerRadius: look.radius(Radius.widget), style: .continuous))
        .environment(\.colorScheme, .dark)
    }

    private func strip(_ title: String, _ droplets: [any Droplet]) -> some View {
        HStack(spacing: Spacing.tiny) {
            Text(title).font(.badge).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
            ForEach(droplets, id: \.info.id) { place($0) }
        }
    }

    private func place(_ droplet: any Droplet) -> some View {
        Place(info: droplet.info, registry: registry, showOptions: options(droplet.info.id), dragged: $dragged)
    }

    private var addPlace: some View {
        let isDropped = dragged.map { !registry.enabledIDs.contains($0) } ?? false
        return Menu {
            ForEach(registry.unused, id: \.info.id) { droplet in
                Button(droplet.info.name, systemImage: droplet.info.symbol) {
                    registry.setEnabled(true, droplet.info.id)
                }
            }
        } label: {
            Label(isDropped ? "Drop here to add it" : "Add a feature", systemImage: "plus")
                .font(.badge)
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .foregroundStyle(.secondary)
        .disabled(registry.unused.isEmpty)
        .dashedBorder(isOver: isOverEnd)
        .onDrop(of: [.plainText], isTargeted: $isOverEnd) { _ in
            defer { dragged = nil }
            guard let dragged, !registry.enabledIDs.contains(dragged) else { return false }
            if let last = registry.order.last, last != dragged {
                registry.move(dragged, beside: last, after: true)
            } else {
                registry.setEnabled(true, dragged)
            }
            return true
        }
    }

    // MARK: Everything else

    private var shelf: some View {
        VStack(alignment: .leading, spacing: Spacing.snug) {
            Text("Not in the island").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            if registry.unused.isEmpty {
                Text("Every feature is in the island. Drag one here to remove it.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 34)
            } else {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.snug), count: 3),
                    spacing: Spacing.snug
                ) {
                    ForEach(registry.unused, id: \.info.id) {
                        ShelfTile(info: $0.info, registry: registry, dragged: $dragged)
                    }
                }
            }
        }
        .padding(Spacing.small)
        .dashedBorder(isOver: isOverShelf)
        .contentShape(.rect)
        .onDrop(of: [.plainText], isTargeted: $isOverShelf) { _ in
            defer { dragged = nil }
            guard let dragged, registry.enabledIDs.contains(dragged) else { return false }
            registry.setEnabled(false, dragged)
            return true
        }
    }
}

extension View {
    fileprivate func dashedBorder(isOver: Bool) -> some View {
        overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(
                    isOver ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.22)),
                    style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])
                )
                .allowsHitTesting(false)
        }
    }

    fileprivate func dragSource(_ info: DropletInfo, _ dragged: Binding<String?>) -> some View {
        onDrag {
            dragged.wrappedValue = info.id
            return NSItemProvider(object: info.id as NSString)
        } preview: {
            Label(info.name, systemImage: info.symbol).padding(Spacing.small)
        }
    }
}

/// A feature that waits to be used.
private struct ShelfTile: View {
    let info: DropletInfo
    let registry: DropletRegistry
    @Binding var dragged: String?

    private var kind: String {
        switch info.placement {
        case .page: "Tab"
        case .widget: "Card"
        case .button: "Button"
        }
    }

    var body: some View {
        HStack(spacing: Spacing.snug) {
            Image(systemName: info.symbol).foregroundStyle(.tint).frame(width: 22)
            Text(info.name).font(.callout).lineLimit(1)
            Text(kind).font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            IconButton("Add \(info.name)", symbol: "plus.circle.fill") { registry.setEnabled(true, info.id) }
        }
        .padding(.leading, Spacing.snug)
        .padding(.vertical, 5)
        .cardSurface(radius: Radius.control)
        .contentShape(.rect)
        .dragSource(info, $dragged)
        .help(info.summary)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(info.name)
    }
}

/// One place in the island, with what is in it.
private struct Place: View {
    enum Target { case before, inside, after }

    let info: DropletInfo
    let registry: DropletRegistry
    let showOptions: (() -> Void)?
    @Binding var dragged: String?
    /// Where a drop would land.
    @State private var target: Target?
    @State private var width: CGFloat = 0
    @State private var isHovered = false

    private var isCard: Bool { info.placement == .widget }

    var body: some View {
        HStack(spacing: Spacing.tiny) {
            Image(systemName: info.symbol).font(.control).foregroundStyle(.tint)
            if isCard { Text(info.name).font(.control).lineLimit(1) }
            if isCard { Spacer(minLength: 0) }
            menu
            if isCard { IconButton("Remove \(info.name)", symbol: "xmark") { registry.setEnabled(false, info.id) } }
        }
        .padding(.leading, isCard ? Spacing.small : Spacing.snug)
        .frame(maxWidth: isCard ? .infinity : nil, maxHeight: isCard ? .infinity : nil)
        .frame(height: isCard ? nil : 28)
        .background(
            .white.opacity(target == .inside ? 0.32 : isHovered ? 0.2 : 0.13),
            in: .rect(cornerRadius: Radius.control, style: .continuous)
        )
        .overlay {
            if target == .inside {
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(.tint, lineWidth: 2)
            }
        }
        .overlay(alignment: target == .after ? .trailing : .leading) {
            if target == .before || target == .after {
                Capsule().fill(.tint).frame(width: 3).offset(x: target == .after ? 4.5 : -4.5)
            }
        }
        .contentShape(.rect)
        .background {
            GeometryReader { proxy in
                Color.clear.onChange(of: proxy.size.width, initial: true) { width = $1 }
            }
        }
        .onHover { isHovered = $0 }
        .dragSource(info, $dragged)
        .onDrop(
            of: [.plainText],
            delegate: PlaceDrop(info: info, width: width, registry: registry, dragged: $dragged, target: $target)
        )
        .contextMenu { choices }
        .help("\(info.name). Drag it to another place.")
        .accessibilityElement(children: .contain)
        .accessibilityLabel(info.name)
        .accessibilityAction(named: "Move earlier") { registry.step(info.id, forward: false) }
        .accessibilityAction(named: "Move later") { registry.step(info.id, forward: true) }
    }

    private var menu: some View {
        Menu {
            choices
        } label: {
            Image(systemName: "chevron.up.chevron.down").font(.badge).frame(width: 22, height: 24)
                .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .foregroundStyle(.secondary)
        .fixedSize()
        .help("Choose what goes here")
        .accessibilityLabel("Change \(info.name)")
    }

    @ViewBuilder private var choices: some View {
        let unused = registry.unused.map(\.info).filter { $0.placement == info.placement }
        let used = registry.droplets.map(\.info).filter {
            $0.placement == info.placement && $0.id != info.id && registry.enabledIDs.contains($0.id)
        }
        if !unused.isEmpty { Section("Put here instead") { list(unused) } }
        if !used.isEmpty { Section("Trade places with") { list(used) } }
        if isCard {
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
        }
        if let showOptions { Button("\(info.name) Settings…", systemImage: "gearshape", action: showOptions) }
        Button("Remove from Island", systemImage: "minus.circle") { registry.setEnabled(false, info.id) }
    }

    private func list(_ infos: [DropletInfo]) -> some View {
        ForEach(infos) { other in
            Button(other.name, systemImage: other.symbol) { registry.put(other.id, inPlaceOf: info.id) }
        }
    }
}

/// The middle of a place takes a feature in, and its edges put one beside it. Text dragged from elsewhere is refused.
private struct PlaceDrop: DropDelegate {
    let info: DropletInfo
    let width: CGFloat
    let registry: DropletRegistry
    @Binding var dragged: String?
    @Binding var target: Place.Target?

    /// A tab cannot become a card, so a feature of another kind only joins the island in its own row.
    private var fits: Bool {
        registry.droplets.first { $0.info.id == dragged }?.info.placement == info.placement
    }

    private func target(at x: CGFloat) -> Place.Target? {
        guard let dragged, dragged != info.id, fits else { return nil }
        return x < width * 0.22 ? .before : x > width * 0.78 ? .after : .inside
    }

    func validateDrop(info: DropInfo) -> Bool { dragged != nil }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        // macOS can call this once more after the drop.
        let new = target(at: info.location.x)
        if target != new { target = new }
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) { target = nil }

    func performDrop(info drop: DropInfo) -> Bool {
        defer { (dragged, target) = (nil, nil) }
        guard let dragged, dragged != info.id else { return false }
        switch target(at: drop.location.x) {
        case .inside: registry.put(dragged, inPlaceOf: info.id)
        case .before: registry.move(dragged, beside: info.id, after: false)
        case .after: registry.move(dragged, beside: info.id, after: true)
        case nil: registry.setEnabled(true, dragged)
        }
        return true
    }
}
