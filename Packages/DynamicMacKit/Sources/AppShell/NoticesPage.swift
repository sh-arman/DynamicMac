import AppKit
import DesignSystem
import DropletKit
import IslandKit
import SwiftUI

struct NoticesPage: View {
    let container: AppContainer

    private static let groups: [(IslandNotice.Priority, title: String, note: String)] = [
        (.urgent, "Important", "Shown even while the island is open, and before all others."),
        (.normal, "Normal", "Wait while the island is open. Several of one kind become one notice."),
        (.low, "In passing", "Shown for a moment. A newer one takes the place of an older one."),
    ]

    var body: some View {
        @Bindable var settings = container.notices
        ForEach(Self.groups, id: \.title) { group in
            Section {
                ForEach(NoticeKind.allCases.filter { $0.priority == group.0 }) {
                    NoticeRow(kind: $0, container: container)
                }
            } header: {
                Text(group.title)
            } footer: {
                Text(group.note)
            }
        }
        Section {
            Picker("Stay for", selection: $settings.length) {
                Text("Short").tag(NoticeLength.short)
                Text("Normal").tag(NoticeLength.normal)
                Text("Long").tag(NoticeLength.long)
            }
            .pickerStyle(.segmented)
            Picker("Sound", selection: $settings.sound) {
                ForEach(["Glass", "Ping", "Pop", "Purr", "Tink"], id: \.self) { Text($0).tag($0) }
            }
            .onChange(of: settings.sound) { NSSound(named: settings.sound)?.play() }
            Toggle(isOn: $settings.showsPreviews) {
                Text("Show what it is about")
                Text("Senders, subjects, event titles, file names and copies. Without it, only that something is new.")
            }
            LabeledContent("Try it") {
                Button("Show Example") { container.island.showExample() }
            }
        } header: {
            Text("Every notice")
        } footer: {
            Text("The bell plays the sound for that kind. The timer has its own.")
        }
        Section {
            Toggle("Quiet hours", isOn: $settings.hasQuietHours)
            if settings.hasQuietHours {
                DatePicker("From", selection: time(\.quietStart), displayedComponents: .hourAndMinute)
                DatePicker("To", selection: time(\.quietEnd), displayedComponents: .hourAndMinute)
                Toggle("Meetings and timers may still appear", isOn: $settings.allowsUrgent)
            }
        } footer: {
            Text(
                "Notices in the quiet hours are left out, not shown later. The unread count, the calendar and your history stay up to date. macOS does not tell apps like this one when a Focus is on, so set the times here."
            )
        }
    }

    private func time(_ path: WritableKeyPath<NoticePreferences, Int>) -> Binding<Date> {
        let day = Calendar.current.startOfDay(for: .now)
        return Binding {
            let minutes = container.notices.values[keyPath: path]
            return Calendar.current.date(bySettingHour: minutes / 60 % 24, minute: minutes % 60, second: 0, of: day)
                ?? day
        } set: {
            let time = Calendar.current.dateComponents([.hour, .minute], from: $0)
            container.notices.values[keyPath: path] = (time.hour ?? 0) * 60 + (time.minute ?? 0)
        }
    }
}

/// How one kind of notice appears, here and on the page of the feature that sends it.
struct NoticeRow: View {
    let kind: NoticeKind
    let container: AppContainer

    var body: some View {
        LabeledContent {
            HStack(spacing: Spacing.small) {
                Toggle(isOn: hasSound) {
                    Image(systemName: hasSound.wrappedValue ? "bell.fill" : "bell.slash").frame(width: 18)
                }
                .toggleStyle(.button)
                .buttonStyle(.borderless)
                .help(hasSound.wrappedValue ? "Plays a sound" : "Silent")
                .accessibilityLabel("Sound for \(kind.title)")
                Picker(kind.title, selection: style) {
                    Text("Open the island").tag(NoticeStyle.full)
                    Text("Beside the notch").tag(NoticeStyle.brief)
                    Text("Off").tag(NoticeStyle.off)
                }
                .labelsHidden()
                .fixedSize()
            }
        } label: {
            Label {
                Text(kind.title)
            } icon: {
                Image(systemName: kind.symbol).foregroundStyle(kind.tint).frame(width: 24)
            }
        }
    }

    private var style: Binding<NoticeStyle> {
        Binding {
            container.notices.values[style: kind]
        } set: {
            container.notices.values[style: kind] = $0
        }
    }

    /// The timer rings like an alarm, also when its notice is off, so it keeps its own switch.
    private var hasSound: Binding<Bool> {
        let (notices, timer) = (container.notices, container.tools.timer)
        return Binding {
            kind == .timer ? timer.hasSound : notices.sounds.contains(kind)
        } set: {
            if kind == .timer {
                timer.hasSound = $0
            } else if $0 {
                notices.sounds.insert(kind)
            } else {
                notices.sounds.remove(kind)
            }
        }
    }
}
