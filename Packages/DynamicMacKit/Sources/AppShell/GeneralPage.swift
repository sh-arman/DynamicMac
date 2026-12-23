import AppKit
import CoreKit
import DesignSystem
import SwiftUI

typealias GeneralSettings = PreferenceStore<GeneralPreferences>

nonisolated struct GeneralPreferences: Preferences {
    var showsMenuBarIcon = true
    /// Otherwise the app starts with only the island and the menu bar icon.
    var opensSettingsAtLaunch = false

    enum CodingKeys: String, CodingKey, CaseIterable {
        case showsMenuBarIcon = "generalMenuBarIcon"
        case opensSettingsAtLaunch = "generalOpensSettings"
    }
}

struct GeneralPage: View {
    let container: AppContainer
    @State private var isConfirming = false

    var body: some View {
        let login = container.loginItem
        @Bindable var general = container.general
        Section("Start") {
            Toggle(
                "Open at login",
                isOn: Binding(get: { login.status != .disabled }, set: { login.setEnabled($0) }))
            if login.status == .needsApproval {
                LabeledContent("Allow DynamicMac in System Settings to finish.") {
                    Button("Open System Settings") { login.openSystemSettings() }
                }
            }
            if login.didFail {
                Text("macOS did not accept this change. Move the app to Applications and try again.")
                    .foregroundStyle(.secondary)
            }
            Toggle("Show this window when DynamicMac starts", isOn: $general.opensSettingsAtLaunch)
        }
        .onAppear { login.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            login.refresh()
        }
        Section {
            Toggle("Show the icon in the menu bar", isOn: $general.showsMenuBarIcon)
        } header: {
            Text("Menu bar")
        } footer: {
            Text("Without the icon, open DynamicMac again from Applications to get back to this window.")
        }
        if let problem = container.problem {
            Section("Storage") {
                StatusCard(
                    title: problem.message, detail: problem.recovery, symbol: "exclamationmark.triangle.fill",
                    tint: .orange)
            }
        }
        Section {
            Button("Reset All Settings…", role: .destructive) { isConfirming = true }
                .confirmationDialog("Reset all settings?", isPresented: $isConfirming) {
                    Button("Reset Settings", role: .destructive) { container.resetSettings() }
                } message: {
                    Text(
                        "This resets appearance, shortcuts, the island and every integration. Your clips, files and apps stay, and so does what is saved, for how long and from which apps."
                    )
                }
            Button("Show Welcome Screen") { container.showOnboarding() }
            Button("Quit DynamicMac") { NSApp.terminate(nil) }
        }
    }
}
