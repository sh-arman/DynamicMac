import AppKit
import DesignSystem
import SwiftUI

/// Scan, look through what was found, confirm.
public struct CleanView: View {
    private let cleaner: Cleaner
    @State private var isConfirming = false

    public init(cleaner: Cleaner) { self.cleaner = cleaner }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            header
            switch cleaner.phase {
            case .start: setup
            case .scanning:
                waiting("Looking through your folders…") { ProgressView().controlSize(.large) }
            case .cleaning(let done, let total):
                waiting("Moving \(done) of \(total) to the Trash…") {
                    ProgressView(value: Double(done), total: Double(max(total, 1))).frame(width: 260)
                }
            case .review: review
            case .finished: result
            }
        }
        .task { await cleaner.readSpace() }
    }

    private var header: some View {
        HStack(spacing: Spacing.large) {
            VStack(alignment: .leading, spacing: Spacing.snug) {
                if let space = cleaner.space {
                    Text("\(space.available, format: .byteCount(style: .file)) free").font(.number)
                    Meter(1 - Double(space.available) / Double(space.total), color: .teal)
                    Text("of \(space.total, format: .byteCount(style: .file))").font(.detail)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: 280)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: Spacing.snug) {
                if cleaner.isBusy {
                    Button("Cancel") { cleaner.cancel() }.quietButton().controlSize(.large)
                } else {
                    Button(cleaner.phase == .start ? "Scan" : "Scan Again") { cleaner.scan() }
                        .prominentButton().controlSize(.large)
                        .disabled(cleaner.allowed.isEmpty)
                }
                Text(
                    cleaner.lastCleaning.map { "Last cleaned \($0.date.formatted(.relative(presentation: .named)))" }
                        ?? "Never cleaned"
                )
                .font(.detail).foregroundStyle(.secondary)
            }
        }
        .padding(Spacing.card)
        .cardSurface()
    }

    private var setup: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                Text("Choose where DynamicMac may look. You see every file before anything moves to the Trash.")
                    .foregroundStyle(.secondary)
                ForEach(CleanKind.allCases) { kind in
                    FolderRow(cleaner: cleaner, kind: kind)
                        .padding(Spacing.card).cardSurface()
                }
            }
        }
        .scrollIndicators(.never)
    }

    private func waiting(_ text: String, @ViewBuilder _ indicator: () -> some View) -> some View {
        VStack(spacing: Spacing.medium) {
            indicator()
            Text(text).foregroundStyle(.secondary).monospacedDigit()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private var review: some View {
        if cleaner.items.isEmpty {
            EmptyMessage(
                "Nothing to clean", detail: "No old or large files in the folders you allowed.", symbol: "sparkles")
            unreadable
        } else {
            List {
                ForEach(CleanKind.allCases) { kind in
                    let items = cleaner.items.filter { $0.kind == kind }
                    if !items.isEmpty { KindSection(cleaner: cleaner, kind: kind, items: items) }
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .rounded(Radius.card)
            unreadable
            let selected = cleaner.selected
            let size = selected.reduce(0) { $0 + $1.size }
            HStack {
                VStack(alignment: .leading, spacing: Spacing.hair) {
                    Text("\(selected.count) selected, \(size, format: .byteCount(style: .file))").font(.headline)
                    Text("The space is free once you empty the Trash.").font(.detail).foregroundStyle(.secondary)
                }
                .monospacedDigit()
                Spacer()
                Button("Move to Trash…") { isConfirming = true }
                    .prominentButton().controlSize(.large).disabled(selected.isEmpty)
            }
            .confirmationDialog(
                "Move \(selected.count) \(selected.count == 1 ? "item" : "items") to the Trash?",
                isPresented: $isConfirming
            ) {
                Button("Move to Trash", role: .destructive) { cleaner.clean() }
            } message: {
                Text(
                    "\(size.formatted(.byteCount(style: .file))) in total. You can put everything back until you empty the Trash."
                )
            }
        }
    }

    @ViewBuilder private var unreadable: some View {
        if !cleaner.unreadable.isEmpty {
            let names = cleaner.unreadable.map(\.title).sorted().formatted(.list(type: .and))
            Label("Not readable: \(names). Allow the folder again.", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
    }

    private var result: some View {
        ScrollView {
            VStack(spacing: Spacing.medium) {
                Image(systemName: cleaner.removed.count > 0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.largeSymbol).foregroundStyle(cleaner.removed.count > 0 ? .green : .orange)
                    .accessibilityHidden(true)
                Text(Cleaner.summary(cleaner.removed.count, cleaner.removed.size)).font(.headline)
                Text("The space is free once you empty the Trash.").foregroundStyle(.secondary)
                if !cleaner.failures.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.snug) {
                        Text("Left in place").font(.cardTitle)
                        ForEach(cleaner.failures.prefix(50)) { failure in
                            Text(failure.name).lineLimit(1).truncationMode(.middle)
                            Text(failure.reason).font(.detail).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Spacing.card)
                    .cardSurface()
                }
            }
            .padding(.top, Spacing.huge)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct KindSection: View {
    let cleaner: Cleaner
    let kind: CleanKind
    let items: [CleanItem]

    var body: some View {
        let urls = Set(items.map(\.url))
        Section {
            ForEach(items) { item in
                HStack(spacing: Spacing.small) {
                    Toggle(isOn: isSelected(item.url)) {
                        HStack(spacing: Spacing.small) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path(percentEncoded: false)))
                                .resizable().scaledToFit().frame(width: 20, height: 20).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(item.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                Text(item.url.deletingLastPathComponent().path(percentEncoded: false))
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            }
                        }
                    }
                    .toggleStyle(.checkbox)
                    Spacer(minLength: Spacing.small)
                    Text(item.date, format: .dateTime.day().month().year()).foregroundStyle(.secondary)
                    Text(item.size, format: .byteCount(style: .file)).monospacedDigit()
                        .frame(width: 76, alignment: .trailing)
                    IconButton("Show in Finder", symbol: "magnifyingglass") {
                        NSWorkspace.shared.activateFileViewerSelecting([item.url])
                    }
                }
                .font(.detail)
            }
        } header: {
            HStack(spacing: Spacing.small) {
                SymbolTile(kind.symbol, color: kind.color)
                VStack(alignment: .leading, spacing: 0) {
                    Text(kind.title).font(.headline).foregroundStyle(.primary)
                    Text(kind.explanation).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                let isAll = urls.isSubset(of: cleaner.selection)
                Button(isAll ? "Select None" : "Select All") {
                    if isAll { cleaner.selection.subtract(urls) } else { cleaner.selection.formUnion(urls) }
                }
                .quietButton()
            }
            .padding(.vertical, Spacing.tiny)
        }
    }

    private func isSelected(_ url: URL) -> Binding<Bool> {
        Binding {
            cleaner.selection.contains(url)
        } set: {
            if $0 { cleaner.selection.insert(url) } else { cleaner.selection.remove(url) }
        }
    }
}

struct FolderRow: View {
    let cleaner: Cleaner
    let kind: CleanKind
    @State private var problem: String?

    var body: some View {
        let isAllowed = cleaner.settings.folders[kind.rawValue] != nil
        HStack(spacing: Spacing.medium) {
            SymbolTile(kind.symbol, color: kind.color)
            VStack(alignment: .leading, spacing: Spacing.hair) {
                Text(kind.title)
                Text(problem ?? kind.explanation).font(.caption)
                    .foregroundStyle(problem == nil ? Color.secondary : .orange)
                if isAllowed {
                    Text(cleaner.folderName(of: kind).map { "Looks in \($0)" } ?? "The folder is gone. Allow it again.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: Spacing.small)
            Group {
                if isAllowed { Button("Stop") { cleaner.disallow(kind) } }
                Button(isAllowed ? "Change…" : "Allow…") { problem = cleaner.choose(kind) }
            }
            .disabled(cleaner.isBusy)
        }
    }
}

public struct CleanOptions: View {
    private let cleaner: Cleaner

    private let showsFolders: Bool

    public init(cleaner: Cleaner, showsFolders: Bool) {
        self.cleaner = cleaner
        self.showsFolders = showsFolders
    }

    public var body: some View {
        @Bindable var settings = cleaner.settings
        if showsFolders {
            Section("Folders") {
                ForEach(CleanKind.allCases) { FolderRow(cleaner: cleaner, kind: $0) }
            }
        }
        Section {
            Picker("Logs older than", selection: $settings.logDays) {
                ForEach([1, 7, 30], id: \.self) { Text($0 == 1 ? "1 day" : "\($0) days").tag($0) }
            }
            Picker("Downloads not opened for", selection: $settings.downloadDays) {
                ForEach([30, 90, 180, 365], id: \.self) { Text("\($0) days").tag($0) }
            }
            Picker("Files larger than", selection: $settings.largeMegabytes) {
                ForEach([100, 500, 1000, 5000], id: \.self) { megabytes in
                    Text(Int64(megabytes) * 1_000_000, format: .byteCount(style: .file)).tag(megabytes)
                }
            }
        } header: {
            Text("What to look for")
        } footer: {
            Text(
                "Nothing is ever deleted here. What you confirm goes to the Trash. Links, files in iCloud Drive, the caches of macOS and those of open apps are left alone."
            )
        }
        Section {
            if settings.log.isEmpty {
                Text("Nothing yet.").foregroundStyle(.secondary)
            } else {
                ForEach(Array(settings.log.prefix(10).enumerated()), id: \.offset) { _, record in
                    LabeledContent {
                        Text(record.date, format: .dateTime.day().month().hour().minute())
                    } label: {
                        Text(Cleaner.summary(record.count, record.size))
                        if record.failures > 0 { Text("\(record.failures) left in place") }
                    }
                }
                Button("Clear", role: .destructive) { settings.log = [] }
            }
        } header: {
            Text("Activity")
        } footer: {
            Text("Dates and sizes only. Names are not kept.")
        }
    }
}
