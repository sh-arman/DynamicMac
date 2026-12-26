import AppKit
import BuiltInDroplets
import CoreKit
import DesignSystem
import SwiftUI

typealias GeneralSettings = PreferenceStore<GeneralPreferences>

nonisolated struct GeneralPreferences: Preferences {
    var showsMenuBarIcon = true
    var showsDockIcon = true
    /// Otherwise the app starts with only the island and the menu bar icon.
    var opensSettingsAtLaunch = false
    var savesPower = false
    /// Low-power mode also starts and ends with that of the Mac.
    var followsLowPowerMode = true

    enum CodingKeys: String, CodingKey, CaseIterable {
        case showsDockIcon = "generalDockIcon"
        case showsMenuBarIcon = "generalMenuBarIcon"
        case opensSettingsAtLaunch = "generalOpensSettings"
        case savesPower = "generalSavesPower"
        case followsLowPowerMode = "generalFollowsLowPowerMode"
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
            Toggle("Open the main window when DynamicMac starts", isOn: $general.opensSettingsAtLaunch)
        }
        .onAppear { login.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            login.refresh()
        }
        Section {
            Toggle("Show DynamicMac in the menu bar", isOn: $general.showsMenuBarIcon)
            Toggle("Show DynamicMac in the Dock", isOn: $general.showsDockIcon)
                .onChange(of: general.showsDockIcon) { container.applyDockIcon() }
        } header: {
            Text("Menu bar and Dock")
        } footer: {
            Text(
                "Without both, use the gear in the island, or open DynamicMac again from Applications to get back here."
            )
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
                        "Resets how the app looks and works. Your clips, files, notes and accounts stay."
                    )
                }
            Button("Show Welcome Screen") { container.showOnboarding() }
            Button("Quit DynamicMac") { NSApp.terminate(nil) }
        }
        Section {
            UninstallButton(container: container)
        } footer: {
            Text("Dragging the app to the Trash yourself keeps your data, so that a new copy can go on with it.")
        }
    }
}

struct PerformancePage: View {
    let container: AppContainer

    var body: some View {
        @Bindable var general = container.general
        Section {
            Toggle("Low-power mode", isOn: $general.savesPower)
            Toggle("Also while the Mac is in Low Power Mode", isOn: $general.followsLowPowerMode)
            if container.appearance.savesPower {
                Label("Low-power mode is on now", systemImage: "leaf.fill").foregroundStyle(.green)
            }
        } footer: {
            Text(
                "Checks less often, with solid backgrounds and no movement. On battery it slows down a little by itself."
            )
        }
        .onChange(of: general.values) { container.applyPower() }
        Section {
            OwnUseRow()
        } header: {
            Text("DynamicMac now")
        } footer: {
            Text(
                "100% is one whole core. Drawing the windows is done by macOS and is not included. A page that nobody can see does no work."
            )
        }
    }
}
