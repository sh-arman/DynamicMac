import AppKit
import DesignSystem
import SwiftUI

public struct AppIcon: View {
    private let bundleID: String

    public init(bundleID: String) {
        self.bundleID = bundleID
    }

    public var body: some View {
        if let icon = Self.icon(of: bundleID) {
            Image(nsImage: icon).resizable().scaledToFit()
        } else {
            Image(systemName: "app.dashed").resizable().scaledToFit().foregroundStyle(.secondary)
        }
    }

    private static let icons: NSCache<NSString, NSImage> = {
        let icons = NSCache<NSString, NSImage>()
        icons.countLimit = 60
        return icons
    }()

    public static func releaseMemory() { icons.removeAllObjects() }

    /// Finding an app and opening its icon takes long, and lists that change every few seconds show the same ones.
    private static func icon(of bundleID: String) -> NSImage? {
        if let icon = icons.object(forKey: bundleID as NSString) { return icon }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let full = NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false))
        var size = CGRect(x: 0, y: 0, width: 128, height: 128)
        let icon =
            full.cgImage(forProposedRect: &size, context: nil, hints: nil)
            .map { NSImage(cgImage: $0, size: NSSize(width: 64, height: 64)) } ?? full
        icons.setObject(icon, forKey: bundleID as NSString)
        return icon
    }
}
