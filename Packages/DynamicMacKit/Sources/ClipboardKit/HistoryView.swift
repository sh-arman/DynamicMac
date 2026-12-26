import AppKit
import DesignSystem
import PersistenceKit
import SwiftUI

/// The whole history, as a page of the main window.
public struct HistoryView: View {
    @Bindable private var model: HistoryModel
    @FocusState private var isSearching: Bool

    public init(model: HistoryModel) { self.model = model }

    private var service: ClipboardService { model.service }

    public var body: some View {
        VStack(spacing: 0) {
            search
            filters
            Divider().opacity(0.5)
            HStack(spacing: 0) {
                list.frame(minWidth: 240, idealWidth: 340, maxWidth: 340)
                Divider().opacity(0.5)
                ClipDetail(clip: model.selected, model: model).frame(maxWidth: .infinity)
            }
            Divider().opacity(0.5)
            footer
        }
        .cardSurface(radius: Radius.widget)
        .onKeys(model.handle)
        .task(id: model.request) { await model.load() }
        .onAppear { model.reset(wantsKeyboard: true) }
        .onChange(of: model.openCount, initial: true) { isSearching = true }
    }

    private var search: some View {
        HStack(spacing: Spacing.medium) {
            Image(systemName: "magnifyingglass").font(.title3).foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("Search clips, links and text in images", text: $model.query.text)
                .textFieldStyle(.plain)
                .font(.title3)
                .focused($isSearching)
            if !model.query.text.isEmpty {
                IconButton("Clear search", symbol: "xmark.circle.fill") { model.query.text = "" }
            }
            if !service.sources.isEmpty {
                Picker("App", selection: $model.query.sourceBundleID) {
                    Text("All apps").tag(String?.none)
                    ForEach(service.sources, id: \.bundleID) { Text($0.name).tag(Optional($0.bundleID)) }
                }
                .labelsHidden()
                .fixedSize()
            }
        }
        .padding(.horizontal, Spacing.large)
        .padding(.top, 18)
        .padding(.bottom, Spacing.medium)
    }

    private var filters: some View {
        FlowRow {
            filter("All", "tray.full", .all)
            filter("Pinned", "pin", .pinned)
            filter("Favorites", "star", .favorites)
            filter("Text", ClipKind.text.symbol, .kind(.text))
            filter("Links", ClipKind.url.symbol, .kind(.url))
            filter("Images", ClipKind.image.symbol, .kind(.image))
            filter("Screenshots", "camera.viewfinder", .screenshots)
            filter("Files", ClipKind.file.symbol, .kind(.file))
            filter("Code", ClipKind.code.symbol, .kind(.code))
            filter("Rich text", ClipKind.richText.symbol, .kind(.richText))
            filter("Colors", ClipKind.color.symbol, .kind(.color))
            ForEach(service.categories) { filter($0.name, "folder", .category($0.id)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.large)
        .padding(.bottom, Spacing.medium)
    }

    private func filter(_ title: String, _ symbol: String, _ scope: ClipQuery.Scope) -> some View {
        Chip(title, symbol: symbol, isSelected: model.query.scope == scope) { model.query.scope = scope }
    }

    @ViewBuilder private var list: some View {
        if !model.hasLoaded {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.clips.isEmpty {
            EmptyMessage(
                model.query == ClipQuery() ? "No clips yet" : "Nothing found",
                detail: model.query == ClipQuery()
                    ? "Copy something in any app and it shows up here." : "Try other words or another filter.",
                symbol: model.query == ClipQuery() ? "doc.on.clipboard" : "magnifyingglass")
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: Spacing.hair) {
                        ForEach(Array(model.clips.enumerated()), id: \.element.id) { index, clip in
                            ClipRow(
                                clip: clip, number: index < 9 ? index + 1 : nil,
                                isSelected: clip.id == model.selectedID,
                                service: service,
                                copy: { model.use(clip) }
                            )
                            .id(clip.id)
                            .onTapGesture(count: 2) { model.use(clip) }
                            .simultaneousGesture(TapGesture().onEnded { model.selectedID = clip.id })
                            .contextMenu { ClipMenu(clip: clip, service: service) }
                            .accessibilityAction { model.use(clip) }
                        }
                    }
                    .padding(Spacing.small)
                }
                .onChange(of: model.selectedID) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: Spacing.medium) {
            KeyHint("↩", "Copy")
            KeyHint("⇧↩", "Plain text")
            KeyHint("⌘P", "Pin")
            KeyHint("⌘D", "Favorite")
            KeyHint("⌘⌫", "Delete")
            Spacer()
            if let problem = service.problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
            } else if service.status == .paused {
                Button("Paused. Resume", systemImage: "play.fill") { service.resume() }.controlSize(.small)
            } else if service.status == .blocked {
                Button("Save Current Copy", systemImage: "square.and.arrow.down") { service.saveNow() }
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, Spacing.large)
        .padding(.vertical, Spacing.small)
    }
}

private struct ClipRow: View {
    let clip: Clip
    let number: Int?
    let isSelected: Bool
    let service: ClipboardService
    let copy: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: Spacing.small) {
            ClipIcon(clip: clip, service: service)
            VStack(alignment: .leading, spacing: Spacing.hair) {
                Text(clip.title.isEmpty ? clip.kind.title : clip.title).lineLimit(1)
                HStack(spacing: Spacing.tiny) {
                    if let source = clip.source { Text(source.name).lineLimit(1) }
                    if clip.source != nil { Text("·") }
                    Text(clip.lastCopiedAt, format: .relative(presentation: .named))
                        .lineLimit(1)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if clip.isFavorite {
                Image(systemName: "star.fill").foregroundStyle(.yellow).accessibilityLabel("Favorite")
            }
            if clip.isPinned { Image(systemName: "pin.fill").foregroundStyle(.orange).accessibilityLabel("Pinned") }
            if isHovered {
                IconButton("Copy", symbol: "doc.on.doc", action: copy)
            } else if let number {
                Text("⌘\(number)").font(.caption.monospaced()).foregroundStyle(.secondary)
            }
        }
        .imageScale(.small)
        .padding(.horizontal, Spacing.small)
        .padding(.vertical, 7)
        .rowSurface(isSelected: isSelected, isHovered: isHovered)
        .showsCopied(service.copiedID == clip.id)
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

private struct ClipDetail: View {
    let clip: Clip?
    let model: HistoryModel

    var body: some View {
        if let clip {
            VStack(spacing: 0) {
                ClipContent(clip: clip, service: model.service)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider().opacity(0.5)
                information(clip)
            }
        } else {
            Color.clear
        }
    }

    private func information(_ clip: Clip) -> some View {
        HStack(spacing: Spacing.small) {
            if let source = clip.source { SourceIcon(bundleID: source.bundleID, size: 20) }
            VStack(alignment: .leading, spacing: 1) {
                Text(clip.origin == .screenshot ? "Screenshot" : clip.kind.title).font(.callout.weight(.medium))
                Text(details(clip)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            IconButton(clip.isPinned ? "Unpin" : "Pin", symbol: clip.isPinned ? "pin.fill" : "pin") {
                model.perform { await $0.setPinned(!$1.isPinned, $1) }
            }
            IconButton(
                clip.isFavorite ? "Remove from favorites" : "Add to favorites",
                symbol: clip.isFavorite ? "star.fill" : "star"
            ) { model.perform { await $0.setFavorite(!$1.isFavorite, $1) } }
            NewCategoryButton(clip: clip, service: model.service)
            IconButton("Delete", symbol: "trash") { model.perform { await $0.delete($1) } }
        }
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, Spacing.small)
    }

    private func details(_ clip: Clip) -> String {
        let date = clip.lastCopiedAt.formatted(date: .abbreviated, time: .shortened)
        return clip.copyCount > 1 ? "\(date) · copied \(clip.copyCount) times" : date
    }
}

/// Files the clip under a category, or makes a new one.
private struct NewCategoryButton: View {
    let clip: Clip
    let service: ClipboardService
    @State private var isOpen = false
    @State private var name = ""
    @State private var selected: Set<Int64> = []

    var body: some View {
        IconButton("Categories", symbol: "folder.badge.plus") { isOpen.toggle() }
            .popover(isPresented: $isOpen) {
                VStack(alignment: .leading, spacing: Spacing.small) {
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
                    TextField("New category", text: $name)
                        .frame(width: 180)
                        .onSubmit {
                            let newName = name
                            name = ""
                            Task {
                                await service.addCategory(newName, to: clip)
                                await loadSelection()
                            }
                        }
                }
                .padding(Spacing.medium)
                .task(id: clip.id) { await loadSelection() }
            }
    }

    private func loadSelection() async {
        selected = (try? await service.store.categoryIDs(of: clip.id)) ?? []
    }
}

/// The large preview. Loads the full content only for the selected clip.
private struct ClipContent: View {
    let clip: Clip
    let service: ClipboardService
    @State private var text = ""
    @State private var image: NSImage?

    var body: some View {
        Group {
            switch clip.kind {
            case .image: picture
            case .file: files
            case .color: color
            case .url: link
            case .text, .richText, .code: fullText
            }
        }
        .task(id: clip.id) { await load() }
    }

    private var fullText: some View {
        ScrollView {
            Text(text.isEmpty ? clip.excerpt : text)
                .font(clip.kind == .code ? .callout.monospaced() : .body)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(Spacing.large)
        }
    }

    private var picture: some View {
        VStack(spacing: Spacing.small) {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .rounded(Radius.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel(clip.ocrText.isEmpty ? clip.title : "Image with text: \(clip.ocrText)")
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if !clip.ocrText.isEmpty {
                HStack(alignment: .top) {
                    ScrollView {
                        Text(clip.ocrText)
                            .font(.callout)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 74)
                    IconButton("Copy text in image", symbol: "text.viewfinder") { service.copyText(clip.ocrText) }
                }
                .padding(Spacing.small)
                .cardSurface()
            }
        }
        .padding(Spacing.medium)
    }

    private var files: some View {
        VStack(spacing: Spacing.medium) {
            ClipThumbnail(clip: clip, service: service) {
                Image(systemName: "doc.fill").font(.largeSymbol).foregroundStyle(clip.kind.tint)
            }
            .frame(maxWidth: 260, maxHeight: 200)
            .rounded(Radius.small)
            Text(clip.excerpt)
                .font(.callout)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .lineLimit(6)
                .multilineTextAlignment(.center)
        }
        .padding(Spacing.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var color: some View {
        VStack(spacing: Spacing.medium) {
            (ColorValue(clip.excerpt)?.color ?? .clear)
                .frame(width: 180, height: 180)
                .rounded(Radius.widget)
                .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
            Text(clip.title).font(.title3.monospaced()).textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var link: some View {
        VStack(spacing: Spacing.medium) {
            Image(systemName: "link.circle.fill").font(.largeSymbol).foregroundStyle(clip.kind.tint)
            Text(TextClassifier.webURL(clip.excerpt)?.host() ?? "Link").font(.title3.weight(.semibold))
            Text(clip.excerpt)
                .font(.callout)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .lineLimit(5)
                .multilineTextAlignment(.center)
            Button("Open Link") { Task { await service.open(clip) } }.quietButton()
        }
        .padding(Spacing.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func load() async {
        text = ""
        image = nil
        switch clip.kind {
        case .image:
            guard let data = try? await service.store.representations(of: clip.id).first?.data else { return }
            image = await Self.decode(data).map { NSImage(cgImage: $0, size: .zero) }
        case .text, .richText, .code:
            // The excerpt already holds a short clip.
            guard clip.excerpt.count >= 2000 else { return }
            let full = try? await service.store.representations(of: clip.id).first { $0.type == PasteboardReader.text }
            text = full.map { String(String(decoding: $0.data, as: UTF8.self).prefix(100_000)) } ?? ""
        case .url, .file, .color: break
        }
    }

    @concurrent private nonisolated static func decode(_ data: Data) async -> CGImage? {
        ImageTools.image(data, maxPixels: 1600)
    }
}
