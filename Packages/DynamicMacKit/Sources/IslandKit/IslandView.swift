import DesignSystem
import DropletKit
import SwiftUI

struct IslandView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let controller: IslandController

    private var phase: IslandPhase { controller.machine.phase }
    private var layout: IslandLayout { controller.layout }

    /// The closed island without anything to show is exactly the notch.
    private var flare: CGFloat {
        guard layout.usesNotch else { return 0 }
        if phase != .compact { return IslandLayout.flare }
        return controller.visibleSize.width > layout.notchWidth ? 6 : 0
    }

    /// Only at rest. macOS works a shadow out from everything in the island, again for each picture while it moves.
    private var shadow: Double {
        guard phase != .compact, controller.machine.state != .expanding else { return 0 }
        return min(0.35 * controller.appearance.look.shadow, 1)
    }

    private var shape: IslandShape {
        let bottom =
            phase == .compact
            ? (layout.usesNotch ? 10 : layout.headerHeight / 2)
            : controller.appearance.look.radius(Radius.panel) * min(max(controller.settings.corners, 0), 1.4)
        return IslandShape(topRadius: layout.usesNotch ? 0 : bottom, bottomRadius: bottom, flare: flare)
    }

    var body: some View {
        content
            .environment(\.sharesArtwork, true)
            .environment(\.takeKeyboard, TakeKeyboardAction(window: controller.panel))
            .frame(width: controller.visibleSize.width, height: controller.visibleSize.height, alignment: .top)
            .padding(.horizontal, flare)
            .background {
                IslandBackdrop(
                    shape: shape, isOpen: phase != .compact,
                    headerHeight: phase == .notice ? layout.headerHeight : IslandLayout.barHeight)
            }
            .clipShape(Variant.has("noclip") ? AnyShape(Rectangle()) : AnyShape(shape))
            .contentShape(shape)
            .animation(.easeOut(duration: 0.15)) {
                $0.shadow(color: .black.opacity(shadow), radius: shadow > 0 ? 12 : 0, y: shadow > 0 ? 6 : 0)
            }
            .padding(.top, layout.topInset)
            .padding(.horizontal, layout.alignment == .center ? 0 : IslandLayout.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .overlayPreferenceValue(SharedArtwork.Key.self) { artwork in
                GeometryReader { proxy in
                    if let artwork {
                        let frame = proxy[artwork.place]
                        let list = artwork.list.map { proxy[$0] }
                        // Cut off only once it scrolls out of the list, because on its way it is outside too.
                        let visible = list.map { $0.insetBy(dx: -1, dy: -1).contains(frame) } ?? true ? nil : list
                        let mask = visible ?? CGRect(origin: .zero, size: proxy.size)
                        Image(nsImage: artwork.image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: frame.width, height: frame.height)
                            .clipShape(.rect(cornerRadius: artwork.cornerRadius, style: .continuous))
                            .position(x: frame.midX, y: frame.midY)
                            .mask {
                                Rectangle().frame(width: mask.width, height: mask.height)
                                    .position(x: mask.midX, y: mask.midY)
                            }
                            .transition(.opacity.animation(.easeOut(duration: 0.12)))
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .styled(by: controller.appearance)
            .environment(\.showsNoticePreview, controller.showsPreviews)
    }

    private var alignment: Alignment {
        switch layout.alignment {
        case .leading: .topLeading
        case .center: .top
        case .trailing: .topTrailing
        }
    }

    /// - Parameter width: The width that the content is laid out for, if it grows together with the body.
    private func emerging(width: CGFloat? = nil) -> AnyTransition {
        guard controller.appearance.look.motion.reduced(reduceMotion) == .full else { return .opacity }
        let closed = layout.size(.compact, side: CompactIsland.side(for: controller.activities)).width
        return AnyTransition(
            Emerge(speed: controller.settings.motionSpeed, scale: width.map { closed / max($0, 1) } ?? 1))
    }

    /// Always all in one place, so that one can turn into the other.
    private var content: some View {
        ZStack(alignment: .top) {
            switch phase {
            case .compact:
                CompactIsland(
                    activities: controller.activities, notchWidth: layout.notchWidth,
                    side: CompactIsland.side(for: controller.activities)
                )
                .contentShape(.rect)
                .onTapGesture { controller.open(page: nil) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("DynamicMac island")
                .accessibilityValue(controller.activities.map(\.status.text).joined(separator: ", "))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { controller.open(page: nil) }
                .transition(emerging())
            case .notice:
                if let notice = controller.notice {
                    notice.makeView()
                        .id(notice.id)
                        .padding(.horizontal, Spacing.large)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.top, layout.headerHeight)
                        .transition(emerging())
                }
            case .expanded:
                // Laid out once at its final size, which keeps opening cheap.
                let size = controller.openSize
                Group {
                    if Variant.has("empty") {
                        Color.clear
                    } else if Variant.has("group") {
                        ExpandedIsland(controller: controller).geometryGroup()
                    } else if Variant.has("composite") {
                        ExpandedIsland(controller: controller).compositingGroup()
                    } else {
                        ExpandedIsland(controller: controller)
                    }
                }
                .frame(width: size.width, height: size.height)
                .animation(nil, value: size)
                .transition(emerging(width: Variant.has("noscale") ? nil : size.width))
            }
        }
    }
}

/// Fades in once there is room, and is gone before there is none.
private struct Emerge: Transition {
    let speed: Double
    let scale: CGFloat

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.animation(
            (phase.isIdentity ? Animation.easeOut(duration: 0.22).delay(0.08) : .easeOut(duration: 0.14)).speed(speed)
        ) {
            $0.opacity(phase.isIdentity ? 1 : 0)
        }
        // Moves with the body, so that nothing is cut off on the way.
        .scaleEffect(phase.isIdentity ? 1 : scale, anchor: .top)
    }
}

/// Solid black where it meets the notch, and the user's glass below.
private struct IslandBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.look) private var look
    let shape: IslandShape
    let isOpen: Bool
    let headerHeight: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            if isOpen { Pane(shape: shape, fill: look.island, isInMotion: true) }
            // Always here, because a view that comes in late would trail behind the growing body.
            if scheme == .dark { Color(white: 0.11).opacity(look.islandShade) }
            shape.fill(.black.opacity(isOpen ? 0 : 1))
            // Never changes, so the menu bar cannot shine through while the rest fades.
            VStack(spacing: 0) {
                Color.black.frame(height: headerHeight)
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: scheme == .dark ? 120 : 8)
            }
            .frame(height: 0, alignment: .top)
        }
    }
}

private struct ExpandedIsland: View {
    @Environment(\.look) private var look
    let controller: IslandController

    private var pages: [any Droplet] { controller.registry.pages }
    private var selected: (any Droplet)? { pages.first { $0.info.id == controller.page } }

    var body: some View {
        VStack(spacing: 0) {
            header.frame(height: IslandLayout.barHeight)
            if let notice = controller.urgentNotice {
                notice.makeView()
                    .id(notice.id)
                    .padding(.horizontal, Spacing.medium)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .cardSurface(radius: Radius.widget)
                    .padding([.horizontal, .bottom], Spacing.medium)
                    .frame(height: IslandLayout.noticeHeight)
            }
            Group {
                if let selected {
                    selected.makeView()
                } else {
                    HomePage(controller: controller)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding([.horizontal, .bottom], Spacing.medium)
            .overlay {
                if controller.machine.state == .dragging {
                    RoundedRectangle(cornerRadius: look.radius(Radius.widget), style: .continuous)
                        .strokeBorder(.tint, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                        .padding(Spacing.small)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                tabs(isNamed: true)
                tabs(isNamed: false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: controller.layout.notchWidth)
            ViewThatFits(in: .horizontal) {
                buttons(isComplete: true)
                buttons(isComplete: false)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, Spacing.medium)
        // The header is always black, like the notch.
        .environment(\.colorScheme, .dark)
    }

    private func tabs(isNamed: Bool) -> some View {
        HStack(spacing: Spacing.hair) {
            Tab(title: "Home", symbol: "house.fill", badge: nil, isSelected: selected == nil, isNamed: isNamed) {
                controller.select(nil)
            }
            ForEach(pages, id: \.info.id) { droplet in
                Tab(
                    title: droplet.info.name, symbol: droplet.info.symbol, badge: droplet.badge,
                    isSelected: selected?.info.id == droplet.info.id, isNamed: isNamed
                ) { controller.select(droplet.info.id) }
            }
        }
        .padding(Spacing.hair)
        .background(.white.opacity(0.07), in: .capsule)
        .overlay { Capsule().strokeBorder(.white.opacity(0.14)) }
        .animation(look.motion.quick, value: controller.page)
    }

    /// Buttons from Droplets make way first when there is little room.
    private func buttons(isComplete: Bool) -> some View {
        HStack(spacing: Spacing.snug) {
            if isComplete { ForEach(controller.registry.buttons, id: \.info.id) { $0.makeView() } }
            RoundButton(
                controller.isEditing ? "Done" : "Edit Island",
                symbol: controller.isEditing ? "checkmark" : "square.grid.2x2", isSelected: controller.isEditing
            ) {
                if controller.isEditing { controller.finishEditing() } else { controller.edit() }
            }
            RoundButton(
                controller.machine.isPinned ? "Unpin" : "Keep Open",
                symbol: controller.machine.isPinned ? "pin.fill" : "pin", isSelected: controller.machine.isPinned
            ) { controller.togglePin() }
            RoundButton("Settings", symbol: "gearshape.fill") {
                controller.close()
                controller.openSettings()
            }
            RoundButton("Close", symbol: "xmark") { controller.close() }
        }
    }
}

/// A tab in the header. Only the selected one shows its name.
private struct Tab: View {
    let title: String
    let symbol: String
    let badge: Int?
    let isSelected: Bool
    let isNamed: Bool
    let select: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: Spacing.snug) {
                Image(systemName: symbol)
                if isSelected, isNamed { Text(title).fixedSize() }
                if let badge {
                    Text(badge, format: .number).font(.caption2.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .font(.cardTitle)
            .padding(.horizontal, isSelected && isNamed ? 16 : 9)
            .frame(height: 28)
            .background(.white.opacity(isSelected ? 0.22 : isHovered ? 0.1 : 0), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(title)
        .accessibilityLabel(title)
        .accessibilityValue(badge.map { "\($0) items" } ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct HomePage: View {
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let controller: IslandController

    private var registry: DropletRegistry { controller.registry }

    var body: some View {
        if controller.isEditing {
            ScrollView { LayoutEditor(registry: registry, rows: controller.layout.metrics.rows) }.scrollIndicators(
                .never)
        } else if registry.cards.isEmpty {
            VStack(spacing: Spacing.small) {
                Text(registry.widgets.isEmpty ? "Home is empty" : "Nothing is playing").font(.headline)
                Button("Add Features") { controller.edit() }.quietButton()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if fits {
            cards.frame(maxHeight: .infinity, alignment: .top)
        } else {
            ScrollView { cards }
                .scrollIndicators(.never)
                .transformAnchorPreference(key: SharedArtwork.Key.self, value: .bounds) { $0?.list = $1 }
        }
    }

    /// A list would take the swipes, so there is one only when the cards do not fit.
    private var fits: Bool {
        let rows = controller.layout.metrics.rows
        return WidgetGrid.rows(WidgetGrid.places(registry.cards.map { registry.card(for: $0, rows: rows) })) <= rows
    }

    private var cards: some View {
        WidgetGrid(spacing: controller.settings.cardSpacing) {
            ForEach(registry.cards, id: \.info.id) { droplet in
                droplet.makeView()
                    .padding(Spacing.card)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .cardSurface(radius: Radius.widget)
                    .layoutValue(
                        key: WidgetGrid.Size.self,
                        value: registry.card(for: droplet, rows: controller.layout.metrics.rows)
                    )
                    .transition(.opacity)
            }
        }
        .animation(look.motion.reduced(reduceMotion).quick, value: registry.cards.map(\.info.id))
    }
}
