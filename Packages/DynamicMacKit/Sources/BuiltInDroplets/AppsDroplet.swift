import AppKit
import DesignSystem
import DropletKit
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// Apps the user dragged into the island.
@Observable
public final class AppsDroplet: Droplet {
    public let info = DropletInfo(
        id: "apps", name: "Apps", symbol: "square.grid.3x3.fill",
        summary: "Your favorite apps. Drag them in from Finder.",
        placement: .widget)
    private(set) var apps: [String] { didSet { defaults.set(apps, forKey: "favoriteApps") } }
    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        apps = defaults.stringArray(forKey: "favoriteApps") ?? []
    }

    public func start() {}
    public func stop() {}
    public func makeView() -> AnyView { AnyView(AppsWidget(info: info, droplet: self)) }

    /// Returns `false` unless every item is an app.
    @discardableResult public func add(_ urls: [URL]) -> Bool {
        let ids = urls.filter { $0.pathExtension == "app" }.compactMap { Bundle(url: $0)?.bundleIdentifier }
        guard !ids.isEmpty, ids.count == urls.count else { return false }
        for id in ids where !apps.contains(id) { apps.append(id) }
        return true
    }

    func remove(_ id: String) { apps.removeAll { $0 == id } }

    func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = .applicationDirectory
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK { add(panel.urls) }
    }
}

private struct AppsWidget: View {
    let info: DropletInfo
    let droplet: AppsDroplet

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.snug) {
            HStack(spacing: 0) {
                WidgetHeader(info: info).layoutPriority(1)
                IconButton("Add Apps", symbol: "plus") { droplet.choose() }.frame(height: 14)
            }
            if droplet.apps.isEmpty {
                Prompt("Drag apps here from Finder.", symbol: "square.and.arrow.down.on.square")
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 38), spacing: Spacing.snug)], spacing: Spacing.snug)
                    {
                        ForEach(droplet.apps, id: \.self) { id in
                            Button {
                                Automation.launch(id)
                            } label: {
                                AppIcon(bundleID: id).frame(width: 38, height: 38).contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .help(name(id))
                            .accessibilityLabel("Open \(name(id))")
                            .contextMenu { Button("Remove from Island") { droplet.remove(id) } }
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
    }

    private func name(_ id: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.deletingPathExtension().lastPathComponent ?? id
    }
}
