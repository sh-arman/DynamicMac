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

    /// The file holds sizes up to 1024 pixels. Drawn once at the largest size on the screen, one takes 64 KB.
    private static func small(_ icon: NSImage) -> NSImage? {
        let pixels = 128
        guard
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
            let context = NSGraphicsContext(bitmapImageRep: bitmap)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        let frame = NSRect(x: 0, y: 0, width: pixels, height: pixels)
        icon.draw(in: frame)
        let small = NSImage(size: NSSize(width: pixels / 2, height: pixels / 2))
        small.addRepresentation(bitmap)
        return small
    }

    public static func releaseMemory() { icons.removeAllObjects() }

    /// Finding an app and opening its icon takes long, and lists that change every few seconds show the same ones.
    private static func icon(of bundleID: String) -> NSImage? {
        if let icon = icons.object(forKey: bundleID as NSString) { return icon }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let full = NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false))
        let icon = small(full) ?? full
        icons.setObject(icon, forKey: bundleID as NSString)
        return icon
    }
}
