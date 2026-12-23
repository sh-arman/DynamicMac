import AppKit
import CoreKit
import DesignSystem
import DropletKit
@preconcurrency import EventKit
import Observation
import SwiftUI

public typealias CalendarSettings = PreferenceStore<CalendarPreferences>

public nonisolated struct CalendarPreferences: Preferences {
    var hiddenCalendars: Set<String> = []
    var days = 2
    var showsAllDay = false
    var showsOnlyMeetings = false
    /// 0 is no reminder.
    var reminderMinutes = 5
    var remindsOnlyMeetings = true
    var showsCountdown = true

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case hiddenCalendars = "calendarHidden"
        case days = "calendarDays"
        case showsAllDay = "calendarAllDay"
        case showsOnlyMeetings = "calendarOnlyMeetings"
        case reminderMinutes = "calendarReminder"
        case remindsOnlyMeetings = "calendarRemindMeetings"
        case showsCountdown = "calendarCountdown"
    }
}

@Observable
public final class CalendarDroplet: Droplet {
    public let info = DropletInfo(
        id: "calendar", name: "Calendar", symbol: "calendar", summary: "Your next events and meetings, ready to join.",
        placement: .widget, startsWide: true)

    struct Event: Identifiable, Equatable {
        let id: String
        let title: String
        let start: Date
        let isAllDay: Bool
        let color: Color
        let meeting: URL?
    }

    struct Source: Identifiable {
        let id: String
        let name: String
        let calendars: [(id: String, name: String, color: Color)]
    }

    enum Access { case unknown, denied, granted }

    let settings: CalendarSettings
    private(set) var access = Access.unknown
    private(set) var events: [Event] = []
    private(set) var now = Date.now
    @ObservationIgnored private var store: EKEventStore?
    @ObservationIgnored private var observer: (any NSObjectProtocol)?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var loadedAt = Date.distantPast
    @ObservationIgnored private var reminded: Set<String> = []
    @ObservationIgnored private let present: (IslandNotice) -> Void

    public init(defaults: UserDefaults, present: @escaping (IslandNotice) -> Void) {
        settings = CalendarSettings(defaults: defaults)
        self.present = present
    }

    public var status: CompactStatus? {
        guard settings.showsCountdown, let next = events.first(where: { !$0.isAllDay && $0.start > now }) else {
            return nil
        }
        let minutes = Int((next.start.timeIntervalSince(now) / 60).rounded(.up))
        guard minutes <= 10 else { return nil }
        return CompactStatus(
            symbol: next.meeting == nil ? "calendar" : "video.fill", text: "in \(minutes) min", tint: .cyan)
    }

    public func start() {
        readAccess()
        guard access == .granted, observer == nil else { return }
        let store = EKEventStore()
        self.store = store
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) {
            [weak self] _ in MainActor.assumeIsolated { self?.load() }
        }
        task = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    public func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        task?.cancel()
        (observer, task, store) = (nil, nil, nil)
        loadedAt = .distantPast
        events = []
    }

    public func makeView() -> AnyView { AnyView(CalendarWidget(info: info, droplet: self)) }

    func requestAccess() async {
        _ = try? await EKEventStore().requestFullAccessToEvents()
        start()
    }

    /// Every calendar on this Mac, by account.
    var sources: [Source] {
        let groups = Dictionary(grouping: store?.calendars(for: .event) ?? [], by: { $0.source?.title ?? "Other" })
        return groups.sorted { $0.key < $1.key }.map { name, calendars in
            Source(
                id: name, name: name,
                calendars: calendars.sorted { $0.title < $1.title }.map {
                    ($0.calendarIdentifier, $0.title, Color(cgColor: $0.cgColor))
                })
        }
    }

    /// Reading events is the slow part, and macOS reports changes, so most ticks only move the clock.
    private func tick() {
        if Date.now.timeIntervalSince(loadedAt) > 300 {
            load()
        } else {
            now = .now
            remind()
        }
    }

    func load() {
        now = .now
        loadedAt = now
        guard let store,
            let end = Calendar.current.date(
                byAdding: .day, value: settings.days, to: Calendar.current.startOfDay(for: now))
        else { return }
        let calendars = store.calendars(for: .event).filter {
            !settings.hiddenCalendars.contains($0.calendarIdentifier)
        }
        // An empty list would mean every calendar.
        guard !calendars.isEmpty else {
            events = []
            return
        }
        let found = store.events(matching: store.predicateForEvents(withStart: now, end: end, calendars: calendars))
        let next =
            found.filter { $0.status != .canceled && (settings.showsAllDay || !$0.isAllDay) }
            .sorted { $0.startDate < $1.startDate }
            .prefix(60)
            .map { event in
                Event(
                    id: "\(event.eventIdentifier ?? "")\(event.startDate.timeIntervalSince1970)",
                    title: event.title ?? "Untitled", start: event.startDate, isAllDay: event.isAllDay,
                    color: Color(cgColor: event.calendar.cgColor),
                    meeting: MeetingLink.find(in: event.url, event.location, event.notes))
            }
            .filter { !settings.showsOnlyMeetings || $0.meeting != nil }
            .prefix(20)
        if events != Array(next) { events = Array(next) }
        remind()
    }

    private func remind() {
        for event in events where Self.isDue(event, now: now, settings: settings) && reminded.insert(event.id).inserted
        {
            present(IslandNotice(duration: .seconds(15)) { AnyView(EventNotice(event: event)) })
        }
    }

    static func isDue(_ event: Event, now: Date, settings: CalendarSettings) -> Bool {
        let left = event.start.timeIntervalSince(now)
        return settings.reminderMinutes > 0 && !event.isAllDay && left > 0
            && left <= Double(settings.reminderMinutes) * 60 && (event.meeting != nil || !settings.remindsOnlyMeetings)
    }

    private func readAccess() {
        access =
            switch EKEventStore.authorizationStatus(for: .event) {
            case .fullAccess: .granted
            case .notDetermined: .unknown
            default: .denied
            }
    }
}

private struct JoinButton: View {
    let meeting: URL

    var body: some View {
        Button {
            NSWorkspace.shared.open(meeting)
        } label: {
            Label("Join", systemImage: "video.fill")
        }
        .prominentButton()
        .controlSize(.small)
        .help(MeetingLink.service(of: meeting).map { "Join with \($0)" } ?? "Join")
    }
}

private struct EventNotice: View {
    let event: CalendarDroplet.Event

    var body: some View {
        HStack(spacing: Spacing.medium) {
            Capsule().fill(event.color).frame(width: 4, height: 38)
            VStack(alignment: .leading, spacing: Spacing.hair) {
                Text(event.title).font(.headline).lineLimit(1)
                Text("Starts \(event.start, format: .relative(presentation: .numeric))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if let meeting = event.meeting { JoinButton(meeting: meeting) }
        }
    }
}

private struct CalendarWidget: View {
    let info: DropletInfo
    let droplet: CalendarDroplet

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.snug) {
            WidgetHeader(info: info)
            switch droplet.access {
            case .unknown:
                Prompt("See your next events and join meetings.", symbol: "calendar.badge.plus") {
                    Button("Connect") { Task { await droplet.requestAccess() } }
                }
            case .denied:
                Prompt("Calendar access is off.", symbol: "calendar.badge.exclamationmark") {
                    Button("Open Settings") { CalendarOptions.openPrivacySettings() }
                }
            case .granted:
                if droplet.events.isEmpty {
                    Prompt("Nothing coming up.", symbol: "calendar.badge.checkmark")
                }
                ForEach(droplet.events.prefix(3)) { EventRow(event: $0) }
            }
        }
        .task { droplet.load() }
    }
}

private struct EventRow: View {
    let event: CalendarDroplet.Event

    var body: some View {
        HStack(spacing: Spacing.snug) {
            Capsule().fill(event.color).frame(width: 3, height: 16)
            Text(time).foregroundStyle(.secondary).monospacedDigit()
            Text(event.title).lineLimit(1)
            Spacer(minLength: 0)
            if let meeting = event.meeting {
                Button("Join") { NSWorkspace.shared.open(meeting) }
                    .buttonStyle(.plain)
                    .fontWeight(.semibold)
                    .foregroundStyle(.tint)
                    .accessibilityLabel("Join \(event.title)")
            }
        }
        .font(.caption)
    }

    private var time: String {
        let isToday = Calendar.current.isDateInToday(event.start)
        if event.isAllDay { return isToday ? "Today" : event.start.formatted(.dateTime.weekday()) }
        return event.start.formatted(isToday ? .dateTime.hour().minute() : .dateTime.weekday().hour().minute())
    }
}

/// The options for calendars and meetings in Settings.
public struct CalendarOptions: View {
    private let droplet: CalendarDroplet

    public init(droplet: CalendarDroplet) {
        self.droplet = droplet
    }

    static func openPrivacySettings() {
        Automation.open("x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")
    }

    public var body: some View {
        @Bindable var settings = droplet.settings
        Group {
            switch droplet.access {
            case .unknown:
                LabeledContent("Not connected yet") {
                    Button("Connect") { Task { await droplet.requestAccess() } }
                }
            case .denied:
                LabeledContent("Turned off in System Settings") {
                    Button("Allow…", action: Self.openPrivacySettings)
                }
            case .granted:
                ForEach(droplet.sources) { source in
                    DisclosureGroup(source.name) {
                        ForEach(source.calendars, id: \.id) { calendar in
                            Toggle(
                                isOn: Binding {
                                    !settings.hiddenCalendars.contains(calendar.id)
                                } set: {
                                    if $0 {
                                        settings.hiddenCalendars.remove(calendar.id)
                                    } else {
                                        settings.hiddenCalendars.insert(calendar.id)
                                    }
                                }
                            ) {
                                Label {
                                    Text(calendar.name)
                                } icon: {
                                    Circle().fill(calendar.color).frame(width: 10, height: 10)
                                }
                            }
                        }
                    }
                }
            }
            Picker("Show", selection: $settings.days) {
                Text("Today").tag(1)
                Text("Today and tomorrow").tag(2)
                Text("The next 7 days").tag(7)
            }
            Toggle("Show all-day events", isOn: $settings.showsAllDay)
            Toggle("Show only events with a meeting link", isOn: $settings.showsOnlyMeetings)
            Picker("Remind me", selection: $settings.reminderMinutes) {
                Text("Never").tag(0)
                Text("1 minute before").tag(1)
                Text("5 minutes before").tag(5)
                Text("10 minutes before").tag(10)
                Text("15 minutes before").tag(15)
            }
            if settings.reminderMinutes > 0 {
                Toggle("Remind me only about meetings", isOn: $settings.remindsOnlyMeetings)
            }
            Toggle("Count down beside the notch from 10 minutes before", isOn: $settings.showsCountdown)
            AccountsButton()
        }
        .onChange(of: settings.hiddenCalendars) { droplet.load() }
        .onChange(of: settings.days) { droplet.load() }
        .onChange(of: settings.showsAllDay) { droplet.load() }
        .onChange(of: settings.showsOnlyMeetings) { droplet.load() }
    }
}

/// Google and Microsoft accounts are added to macOS, which signs in and syncs. This app never sees a password.
struct AccountsButton: View {
    var body: some View {
        LabeledContent {
            Button("Add Account…") {
                Automation.open("x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension")
            }
        } label: {
            Text("Google, Outlook and Exchange")
            Text("Add the account to this Mac once. macOS signs in and keeps it in sync.")
        }
    }
}
