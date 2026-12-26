import AppKit
import DesignSystem
import PersistenceKit
import SwiftUI
import UniformTypeIdentifiers

extension ClipKind {
    public var title: String {
        switch self {
        case .text: "Text"
        case .richText: "Rich text"
        case .code: "Code"
        case .url: "Link"
        case .image: "Image"
        case .file: "File"
        case .color: "Color"
        }
    }

    public var symbol: String {
        switch self {
        case .text: "text.alignleft"
        case .richText: "textformat"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .url: "link"
        case .image: "photo"
        case .file: "doc"
        case .color: "paintpalette"
        }
    }

    var tint: Color {
        switch self {
        case .text: .blue
        case .richText: .indigo
        case .code: .purple
        case .url: .teal
        case .image: .pink
        case .file: .orange
        case .color: .green
        }
    }
}

extension ColorValue {
    var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha) }
}

/// A small picture of the content: the image, the color, or the kind's symbol.
struct ClipIcon: View {
    let clip: Clip
    let service: ClipboardService
    var size: CGFloat = 34

    var body: some View {
        ClipThumbnail(clip: clip, service: service) {
            if let color = ColorValue(clip.excerpt), clip.kind == .color {
                color.color
            } else {
                Image(systemName: clip.kind.symbol)
                    .font(.system(size: size * 0.42, weight: .medium))
                    .foregroundStyle(clip.kind.tint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(clip.kind.tint.opacity(0.16))
            }
        }
        .frame(width: size, height: size)
        .rounded(size * 0.24)
        .accessibilityHidden(true)
    }
}

/// Shows the stored thumbnail, or `fallback` when the clip has none.
struct ClipThumbnail<Fallback: View>: View {
    let clip: Clip
    let service: ClipboardService
    @ViewBuilder let fallback: Fallback
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            if let image {
                Color.clear.overlay {
                    Image(nsImage: image).resizable().interpolation(.high).scaledToFill()
                }
                .clipped()
            } else {
                fallback
            }
        }
        .task(id: clip.thumbnailHash) { image = await service.thumbnail(for: clip) }
    }
}

struct SourceIcon: View {
    let bundleID: String
    var size: CGFloat = 16

    var body: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false)))
                .resizable()
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}

/// Everything that can be done with a clip, shared by the context menus.
struct ClipMenu: View {
    let clip: Clip
    let service: ClipboardService

    var body: some View {
        Button("Copy", systemImage: "doc.on.doc") { Task { await service.use(clip) } }
        if clip.kind == .richText || clip.kind == .file {
            Button(clip.kind == .file ? "Copy Path" : "Copy as Plain Text", systemImage: "text.alignleft") {
                Task { await service.use(clip, plainText: true) }
            }
        }
        if !clip.ocrText.isEmpty {
            Button("Copy Text in Image", systemImage: "text.viewfinder") { service.copyText(clip.ocrText) }
        }
        if clip.kind == .url {
            Button("Open Link", systemImage: "safari") { Task { await service.open(clip) } }
        }
        if clip.kind == .file {
            Button("Show in Finder", systemImage: "folder") {
                Task { NSWorkspace.shared.activateFileViewerSelecting(await service.files(of: clip).map(\.url)) }
            }
        }
        Divider()
        Button(clip.isPinned ? "Unpin" : "Pin", systemImage: clip.isPinned ? "pin.slash" : "pin") {
            Task { await service.setPinned(!clip.isPinned, clip) }
        }
        Button(
            clip.isFavorite ? "Remove from Favorites" : "Add to Favorites",
            systemImage: clip.isFavorite ? "star.slash" : "star"
        ) { Task { await service.setFavorite(!clip.isFavorite, clip) } }
        if !service.categories.isEmpty {
            CategoryMenu(clip: clip, service: service)
        }
        Divider()
        Button("Delete", systemImage: "trash", role: .destructive) { Task { await service.delete(clip) } }
    }
}

struct CategoryMenu: View {
    let clip: Clip
    let service: ClipboardService
    @State private var selected: Set<Int64> = []

    var body: some View {
        Menu("Category", systemImage: "folder") {
            ForEach(service.categories) { category in
                Toggle(
                    category.name,
                    isOn: Binding {
                        selected.contains(category.id)
                    } set: { isMember in
                        if isMember { selected.insert(category.id) } else { selected.remove(category.id) }
                        Task { await service.setCategory(category, isMember: isMember, clip) }
                    })
            }
        }
        .task(id: clip.id) { selected = (try? await service.store.categoryIDs(of: clip.id)) ?? [] }
    }
}

/// Lets a clip be dragged straight into another app. The content loads only when it is dropped.
/// A copied file goes out as its path, because only the tray holds the sandbox access a file needs.
nonisolated struct DraggedClip: Transferable {
    let clip: Clip
    let store: ClipStore

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { dragged in
            guard let data = try await dragged.store.representations(of: dragged.clip.id).first?.data,
                let png = data.starts(with: [0x89, 0x50, 0x4E, 0x47]) ? data : ImageTools.png(from: data)
            else { throw SkipReason.nothingToSave }
            return png
        }
        .exportingCondition { $0.clip.kind == .image }
        DataRepresentation(exportedContentType: .utf8PlainText) { dragged in
            let text = try await dragged.store.representations(of: dragged.clip.id).first {
                $0.type == PasteboardReader.text
            }
            return text?.data ?? Data(dragged.clip.excerpt.utf8)
        }
        .exportingCondition { $0.clip.kind != .image }
    }
}

extension View {
    /// Says for a moment, on the clip itself, that it was copied.
    func showsCopied(_ isCopied: Bool) -> some View { modifier(CopiedMark(isCopied: isCopied)) }
}

private struct CopiedMark: ViewModifier {
    @Environment(\.look) private var look
    let isCopied: Bool

    func body(content: Content) -> some View {
        content
            .opacity(isCopied ? 0.35 : 1)
            .overlay {
                if isCopied {
                    Label {
                        Text("Copied")
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                    .font(.callout.weight(.semibold))
                    .padding(.horizontal, Spacing.medium)
                    .padding(.vertical, Spacing.snug)
                    .background(.background, in: .capsule)
                    .transition(look.motion == .off ? .identity : .scale(scale: 0.5).combined(with: .opacity))
                    .onAppear { AccessibilityNotification.Announcement("Copied").post() }
                }
            }
            .animation(look.motion == .off ? nil : .spring(duration: 0.3, bounce: 0.4), value: isCopied)
    }
}
