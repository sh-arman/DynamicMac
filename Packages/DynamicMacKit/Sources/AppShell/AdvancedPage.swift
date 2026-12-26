import BuiltInDroplets
import CoreKit
import DesignSystem
import DropletKit
import IslandKit
import SwiftUI

/// Something that does not work, in words that hold no content of the user.
struct Finding: Identifiable, Equatable {
    let title: String
    let detail: String
    /// Where it can be solved.
    var page: SettingsView.Page?

    var id: String { title + detail }
}

extension AppContainer {
    /// Looks at the database, the sign-ins, the permissions of what is connected, and what earlier versions left.
    func findProblems() async -> [Finding] {
        var found: [Finding] = []
        if let problem { found.append(Finding(title: problem.message, detail: problem.recovery)) }
        if let database = storage?.database, await !database.isIntact() {
            found.append(
                Finding(
                    title: "The database is damaged",
                    detail: "Copy what you still need out of DynamicMac, then use Reset Everything."))
        }
        let (calendar, mail, music) = (integrations.calendar, integrations.mail, integrations.music)
        await mail.refresh(olderThan: 60)
        let services: [(any Droplet, [(name: String, text: String)])] = [
            (mail, mail.connectionProblems), (calendar, calendar.connectionProblems), (music, music.connectionProblems),
        ]
        for (droplet, problems) in services where droplets.enabledIDs.contains(droplet.info.id) {
            for problem in problems where !found.contains(where: { $0.title == problem.name }) {
                found.append(Finding(title: problem.name, detail: problem.text, page: .accounts))
            }
        }
        if installation != nil, await integrations.online.hasLeftover() {
            found.append(Finding(title: "Old sign-in", detail: OnlineAccounts.leftover))
        }
        if storage?.clipboard.status == .blocked {
            found.append(
                Finding(title: "Clipboard", detail: "macOS does not let DynamicMac read copies.", page: .permissions))
        }
        if loginItem.status == .needsApproval {
            found.append(Finding(title: "Open at login", detail: "macOS waits for your approval.", page: .general))
        }
        return found
    }

    /// After an update or a new installation, once the accounts had time to answer.
    func checkNewCopy() {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard let self else { return }
            let found = await findProblems()
            // Only how many, never which.
            Log.app.notice("Check of a new copy: \(found.count) problems")
            guard !found.isEmpty else { return }
            island.show(
                IslandNotice(duration: .seconds(8), open: { [weak self] in self?.openSettings(.advanced) }) {
                    AnyView(
                        NoticeLabel("Something needs your attention", symbol: "wrench.adjustable", tint: .orange))
                })
        }
    }
}

struct AdvancedPage: View {
    let container: AppContainer
    @State private var found: [Finding]?
    @State private var isResettingSettings = false
    @State private var isResettingAll = false
    @State private var isRunning = false

    var body: some View {
        Section {
            LabeledContent {
                Button("Check Now") {
                    found = nil
                    Task { found = await container.findProblems() }
                }
                .disabled(found == nil)
            } label: {
                switch found {
                case nil: Label("Checking…", systemImage: "circle.dashed")
                case let found? where found.isEmpty:
                    Label("No problems found", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                case let found?: Text(found.count == 1 ? "1 problem" : "\(found.count) problems")
                }
            }
            ForEach(found ?? []) { finding in
                LabeledContent {
                    if let page = finding.page { Button("Show") { container.openSettings(page) } }
                } label: {
                    Text(finding.title)
                    Text(finding.detail)
                }
            }
        } header: {
            Text("Check-up")
        }
        .task { found = await container.findProblems() }
        Section {
            LabeledContent {
                Button("Reset Settings…") { isResettingSettings = true }
                    .confirmationDialog("Reset all settings?", isPresented: $isResettingSettings) {
                        Button("Reset Settings", role: .destructive) { container.resetSettings() }
                    } message: {
                        Text(
                            "Deletes: how the app looks and works, your layout and saved presets.\nStays: clips, notes, files, accounts and connections."
                        )
                    }
            } label: {
                Text("Settings")
                Text("Your data and accounts stay.")
            }
            LabeledContent {
                Button(isRunning ? "Resetting…" : "Reset Everything…", role: .destructive) { isResettingAll = true }
                    .disabled(isRunning)
                    .confirmationDialog("Delete everything and start again?", isPresented: $isResettingAll) {
                        Button("Delete Everything", role: .destructive) {
                            isRunning = true
                            Task { await container.resetEverything() }
                        }
                    } message: {
                        Text("\(Self.everything) This cannot be undone. \(AppContainer.permissionNote)")
                    }
            } label: {
                Text("Everything")
                Text("Deletes all data and sign-ins, then opens the welcome screen.")
            }
        } header: {
            Text("Reset DynamicMac")
        }
        Section {
            LabeledContent {
                UninstallButton(container: container)
            } label: {
                Text("Uninstall")
                Text("Do this before you delete the app. In Finder alone, macOS keeps its data.")
            }
        }
    }

    static let everything =
        "Deletes your clipboard history, notes, tray, settings and caches, signs out of every account, asks Google to end its access, disconnects every app, and turns off Open at login. Your own files stay where they are."
}

struct UninstallButton: View {
    let container: AppContainer
    @State private var isConfirming = false
    @State private var isRunning = false

    var body: some View {
        Button(isRunning ? "Uninstalling…" : "Uninstall DynamicMac…", role: .destructive) { isConfirming = true }
            .disabled(isRunning)
            .confirmationDialog("Uninstall DynamicMac and delete its data?", isPresented: $isConfirming) {
                Button("Delete Data", role: .destructive) {
                    isRunning = true
                    Task { await container.uninstall() }
                }
            } message: {
                Text(
                    "\(AdvancedPage.everything) This cannot be undone. Then Finder shows the app, for you to move it to the Trash."
                )
            }
    }
}
