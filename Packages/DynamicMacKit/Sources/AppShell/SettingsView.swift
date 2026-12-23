import AppKit
import DesignSystem
import SwiftUI

public struct SettingsView: View {
    private let container: AppContainer

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.large) {
            LoginItemSection(model: container.loginItem)
            Divider()
            storage
        }
        .padding(Spacing.large)
        .frame(width: 440)
        .onAppear { container.loginItem.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            container.loginItem.refresh()
        }
    }

    private var storage: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            if let problem = container.problem {
                StatusCard(
                    title: problem.message, detail: problem.recovery,
                    symbol: "exclamationmark.triangle.fill", tint: .orange)
            } else {
                StatusCard(
                    title: "Storage is ready", detail: "Everything is stored on this Mac.",
                    symbol: "checkmark.circle.fill", tint: .green)
            }
            Button("Show Data Folder") { NSWorkspace.shared.open(container.dataDirectory) }
        }
    }
}

private struct LoginItemSection: View {
    let model: LoginItemModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Toggle(
                "Open at login",
                isOn: Binding(get: { model.status != .disabled }, set: { model.setEnabled($0) }))
            if model.status == .needsApproval {
                Text("Allow DynamicMac in System Settings to finish.")
                    .foregroundStyle(.secondary)
                Button("Open System Settings") { model.openSystemSettings() }
            }
            if model.didFail {
                Text("macOS did not accept this change. Move the app to Applications and try again.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}
