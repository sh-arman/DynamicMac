import AppKit
import DesignSystem
import SwiftUI

public struct AppIcon: View {
    private let bundleID: String

    public init(bundleID: String) {
        self.bundleID = bundleID
    }

    public var body: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false))).resizable().scaledToFit()
        } else {
            Image(systemName: "app.dashed").resizable().scaledToFit().foregroundStyle(.secondary)
        }
    }
}
