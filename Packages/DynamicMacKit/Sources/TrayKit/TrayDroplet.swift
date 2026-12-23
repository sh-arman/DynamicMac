import AppKit
import DesignSystem
import DropletKit
import SwiftUI

public final class TrayDroplet: Droplet {
    public let info = DropletInfo(
        id: "tray", name: "Tray", symbol: "tray.full", summary: "Drop files here now, drag them out later.",
        placement: .page)
    private let service: TrayService
    private let openBoard: () -> Void

    /// `openBoard` leads to the tray in the main window, which has room for a preview.
    public init(service: TrayService, openBoard: @escaping () -> Void) {
        self.service = service
        self.openBoard = openBoard
    }

    public var badge: Int? { service.items.isEmpty ? nil : service.items.count }

    public func start() { Task { await service.reload() } }
    public func stop() {}

    public func makeView() -> AnyView {
        AnyView(
            TrayView(service: service) { [service, openBoard] in
                service.previewed = $0
                openBoard()
            })
    }
}

private struct TrayView: View {
    let service: TrayService
    let preview: (TrayItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            if !service.items.isEmpty || service.problem != nil { TrayHeader(service: service) }
            if service.items.isEmpty {
                EmptyMessage(
                    "Drop files here", detail: "They stay here until you drag them where you need them.",
                    symbol: "arrow.down.doc"
                )
                .cardSurface(radius: Radius.widget)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: Spacing.small) {
                        ForEach(service.items) { TrayTile(item: $0, service: service, preview: preview) }
                    }
                }
                .scrollIndicators(.never)
            }
        }
        // Files may have moved since the last look.
        .task { await service.reload() }
    }
}

struct TrayHeader: View {
    let service: TrayService
    /// The page has its name above already.
    var isPage = false

    var body: some View {
        HStack(spacing: Spacing.hair) {
            Text(title).font(.headline)
            if let problem = service.problem {
                Text(problem).font(.caption).foregroundStyle(.orange).padding(.leading, Spacing.small)
            }
            Spacer()
            if !service.items.isEmpty {
                let targets = service.actionTargets
                ShareLink(items: targets.compactMap(\.url)) {
                    Image(systemName: "square.and.arrow.up").frame(width: 28, height: 24)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Share")
                .accessibilityLabel("Share")
                IconButton("AirDrop", symbol: "dot.radiowaves.left.and.right") { service.airDrop(targets) }
                IconButton("Remove", symbol: "trash") {
                    Task {
                        if service.selection.isEmpty { await service.clear() } else { await service.remove(targets) }
                    }
                }
            }
        }
        .frame(height: 24)
    }

    private var title: String {
        if !service.selection.isEmpty { return "\(service.selection.count) selected" }
        if isPage { return service.items.isEmpty ? "No files" : "Files: \(service.items.count)" }
        return service.items.isEmpty ? "Tray" : "Tray · \(service.items.count)"
    }
}

struct TrayTile: View {
    let item: TrayItem
    let service: TrayService
    let preview: (TrayItem) -> Void
    @Environment(\.look) private var look
    @State private var image: NSImage?
    @State private var isHovered = false

    private var isSelected: Bool { service.selection.contains(item.id) }

    var body: some View {
        VStack(spacing: Spacing.small) {
            Group {
                if item.file == nil {
                    Image(systemName: "questionmark.folder").font(.largeSymbol).foregroundStyle(.orange)
                } else if let image {
                    Image(nsImage: image).resizable().scaledToFit()
                } else {
                    Image(systemName: "doc").font(.largeSymbol).foregroundStyle(.secondary)
                }
            }
            .frame(width: 84, height: 84)
            Text(item.file == nil ? "File not found" : item.record.name)
                .font(.caption)
                .foregroundStyle(item.file == nil ? .secondary : .primary)
                .lineLimit(2)
                .truncationMode(.middle)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 28, alignment: .top)
        }
        .padding(Spacing.small)
        .frame(width: 118)
        .frame(maxHeight: .infinity)
        .cardSurface(isHighlighted: isHovered || isSelected)
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: look.radius(Radius.card), style: .continuous).strokeBorder(
                    .tint, lineWidth: 2)
            }
        }
        .overlay { TrayDragSource(item: item, service: service, preview: preview) }
        .overlay(alignment: .topTrailing) {
            if isHovered {
                IconButton("Remove", symbol: "xmark.circle.fill") { Task { await service.remove([item]) } }
            } else if item.record.isPinned {
                Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.orange).padding(Spacing.small)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .topLeading) {
            if isHovered, item.file != nil { IconButton("Quick Look", symbol: "eye.fill") { preview(item) } }
        }
        .onHover { isHovered = $0 }
        .task(id: item.id) { image = await service.thumbnail(for: item) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.record.name)
        .accessibilityValue(item.file == nil ? "File not found" : item.record.isPinned ? "Pinned" : "")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { service.click(item, extends: false) }
        .accessibilityAction(named: "Open") { service.open(item) }
        .accessibilityAction(named: "Quick Look") { preview(item) }
        .accessibilityAction(named: "Remove") { Task { await service.remove([item]) } }
    }
}
