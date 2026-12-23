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
        placement: .widget)

    struct Event: Identifiable, Equatable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let isAllDay: Bool
        let color: Color
        let meeting: URL?
    }

    struct Source: Identifiable {
        let id: String
        let name: String
        let calendars: [(id: String, name: String, color: Color)]
    }

    public let settings: CalendarSettings
    private(set) var access = Automation.Access.undecided
    private(set) var events: [Event] = []
    private(set) var now = Date.now
    @ObservationIgnored private var store: EKEventStore?
    @ObservationIgnored private var observer: (any NSObjectProtocol)?
    @ObservationIgnored private var task: Task<Void, Never>?
    private(set) var loadedAt = Date.distantPast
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
            symbol: next.meeting == nil ? "calendar" : "video.fill", text: "\(minutes) min", tint: .cyan,
            importance: 3)
    }

    public func start() {
        access = .granted
        now = .now
        events = [
            Event(
                id: "a", title: "Design review", start: now - 840, end: now + 2760, isAllDay: false, color: .green,
                meeting: URL(string: "https://meet.google.com/abc-defg-hij")),
            Event(
                id: "b", title: "Team sync", start: now + 7200, end: now + 9000, isAllDay: false, color: .red,
                meeting: nil),
        ]
        if access == .granted { return }
        guard access == .granted, observer == nil else { return }
        let store = EKEventStore()
        self.store = store
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) {
            [weak self] _ in MainActor.assumeIsolated { self?.load() }
        }
        run()
    }

    private func run() {
        task = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    public func setAwake(_ isAwake: Bool) {
        task?.cancel()
        if isAwake, observer != nil { run() }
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

    static func openPrivacySettings() {
        Automation.open("x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")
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
                    title: event.title ?? "Untitled", start: event.startDate, end: event.endDate,
                    isAllDay: event.isAllDay,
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
            let end = event.start.addingTimeInterval(300)
            present(
                IslandNotice(duration: .seconds(15), priority: .urgent, expires: end) {
                    AnyView(EventNotice(event: event))
                })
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
            case .notDetermined: .undecided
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
            WidgetHeader(info: info, open: ("Open Calendar", { Automation.launch("com.apple.iCal") }))
            switch droplet.access {
            case .undecided, .notRunning:
                today("Your next events and meetings") {
                    Button("Connect") { Task { await droplet.requestAccess() } }
                }
            case .denied:
                today("Calendar access is off") {
                    Button("Open Settings") { CalendarDroplet.openPrivacySettings() }
                }
            case .granted:
                let events = droplet.events.filter { $0.end > droplet.now }
                if events.isEmpty {
                    today("Nothing coming up") {}
                } else {
                    ViewThatFits(in: .vertical) {
                        list(events.prefix(4))
                        list(events.prefix(3))
                        list(events.prefix(2))
                        list(events.prefix(1))
                    }
                }
            }
        }
    }

    private func list(_ events: ArraySlice<CalendarDroplet.Event>) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            ForEach(events) { EventRow(event: $0, now: droplet.now) }
        }
    }

    /// The date is worth showing even without a single event.
    private func today(_ text: String, @ViewBuilder action: () -> some View) -> some View {
        HStack(spacing: Spacing.medium) {
            VStack(spacing: -2) {
                Text(droplet.now, format: .dateTime.weekday(.abbreviated)).font(.badge).foregroundStyle(.red)
                Text(droplet.now, format: .dateTime.day()).font(.display)
            }
            .accessibilityElement(children: .combine)
            VStack(alignment: .leading, spacing: Spacing.snug) {
                Text(text).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                action().quietButton()
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
    }
}

private struct EventRow: View {
    let event: CalendarDroplet.Event
    let now: Date

    private var isNow: Bool { !event.isAllDay && event.start <= now }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.tiny) {
            HStack(spacing: Spacing.snug) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(event.title).font(.cardTitle).lineLimit(1)
                    Text(time).font(.caption.weight(.medium)).monospacedDigit()
                        .foregroundStyle(isNow ? .green : .pink).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let meeting = event.meeting {
                    Button {
                        NSWorkspace.shared.open(meeting)
                    } label: {
                        Label("Join", systemImage: "video.fill")
                            .font(.badge)
                            .padding(.horizontal, 9)
                            .frame(height: 22)
                            .foregroundStyle(.black)
                            .background(.green, in: .capsule)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                    .accessibilityLabel("Join \(event.title)")
                }
            }
            if isNow {
                Meter(
                    now.timeIntervalSince(event.start) / max(event.end.timeIntervalSince(event.start), 1), color: .green
                )
            }
        }
    }

    private var time: String {
        let isToday = Calendar.current.isDateInToday(event.start)
        if event.isAllDay { return isToday ? "Today" : event.start.formatted(.dateTime.weekday(.wide)) }
        if isNow {
            let left = Duration.seconds(event.end.timeIntervalSince(now).rounded(.up))
            return "\(left.formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))) left"
        }
        return event.start.formatted(isToday ? .dateTime.hour().minute() : .dateTime.weekday().hour().minute())
    }
}
