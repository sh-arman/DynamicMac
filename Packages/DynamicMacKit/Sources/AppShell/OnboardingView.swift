import AppKit
import ClipboardKit
import DesignSystem
import Observation
import SwiftUI

@Observable
final class OnboardingModel {
    private(set) var isFinished: Bool
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        isFinished = defaults.bool(forKey: "onboardingFinished")
    }

    func finish() {
        isFinished = true
        defaults.set(true, forKey: "onboardingFinished")
    }
}

/// Explains the app and asks before anything is saved.
struct OnboardingView: View {
    let container: AppContainer
    @State private var savesClipboard = true

    var body: some View {
        VStack(spacing: Spacing.large) {
            VStack(spacing: Spacing.small) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 84, height: 84)
                    .accessibilityHidden(true)
                Text("Welcome to DynamicMac").font(.largeTitle.bold())
                Text("Your clipboard, files and quick tools, at the top of the screen.")
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: Spacing.large) {
                feature(
                    "The island", "Move the pointer to the top center of the screen to open it.",
                    "capsule.tophalf.filled")
                feature("Clipboard history", "Press ⇧⌘V to search everything you copied.", "doc.on.clipboard")
                feature(
                    "Meetings, mail and music", "Nothing is connected until you press Connect.",
                    "link")
                feature("File tray", "Drag files to the island and take them out anywhere.", "tray.and.arrow.down")
            }
            VStack(alignment: .leading, spacing: Spacing.snug) {
                Toggle("Save what I copy", isOn: $savesClipboard).toggleStyle(.switch).font(.headline)
                Text(
                    "Copies stay on this Mac. Copies that apps mark as private are skipped, and so is text that looks like a key or a card number. An ordinary password copied as plain text can still be saved, so pause the history when you need to."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Spacing.medium)
            .cardSurface()
            HStack {
                Button("Connect Services…") { finish(at: .settings(.accounts)) }
                Button("Get Started") { finish(at: .place(.dashboard)) }
                    .prominentButton()
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
        .padding(.horizontal, 44)
        .padding(.vertical, Spacing.huge)
        .frame(maxWidth: 600, maxHeight: .infinity)
    }

    private func finish(at route: Navigation.Route) {
        if let clipboard = container.storage?.clipboard {
            clipboard.settings.isEnabled = savesClipboard
            clipboard.refresh()
        }
        container.onboarding.finish()
        container.navigation.route = route
    }

    private func feature(_ title: String, _ detail: String, _ symbol: String) -> some View {
        HStack(spacing: Spacing.medium) {
            Image(systemName: symbol).font(.title2).foregroundStyle(.tint).frame(width: 34).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.hair) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
