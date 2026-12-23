import AppKit
import DesignSystem
import SwiftUI

struct AppIcon: View {
    let bundleID: String

    var body: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false))).resizable().scaledToFit()
        } else {
            Image(systemName: "app.dashed").resizable().scaledToFit().foregroundStyle(.secondary)
        }
    }
}

/// One connected app in Settings: what it is, whether macOS allows it, and a switch.
struct AppRow: View {
    let bundleID: String
    let name: String
    var detail: String?
    let access: Automation.Access?
    @Binding var isOn: Bool
    let connect: () async -> Void

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: Spacing.medium) {
                AppIcon(bundleID: bundleID).frame(width: 28, height: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name)
                    Text([detail, state].compactMap(\.self).joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if isOn, access == .undecided {
                    Button("Connect") { Task { await connect() } }.controlSize(.small)
                } else if isOn, access == .denied {
                    Button("Allow…") { Automation.openPrivacySettings() }.controlSize(.small)
                }
            }
        }
    }

    private var state: String {
        guard Automation.isInstalled(bundleID) else { return "Not installed" }
        return switch access {
        case .granted: "Connected"
        case .denied: "Turned off in System Settings"
        case .undecided: "Not connected yet"
        case .notRunning, nil: "Open \(name) to connect"
        }
    }
}
