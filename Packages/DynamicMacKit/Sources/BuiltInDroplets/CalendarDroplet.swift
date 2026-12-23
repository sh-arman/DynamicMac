import AppKit
import CoreKit
import DesignSystem
import DropletKit
@preconcurrency import EventKit
import Observation
import SwiftUI

public typealias CalendarSettings = PreferenceStore<CalendarPreferences>

/// How much of the calendar the card shows.
public nonisolated enum CalendarSpan: String, Codable, CaseIterable, Identifiable, Sendable {
    case day = "Day"
    case week = "Week"
    case month = "Month"

    public var id: Self { self }
}

public nonisolated struct CalendarPreferences: Preferences {
    var hiddenCalendars: Set<String> = []
    var span = CalendarSpan.day
    var showsAllDay = false
    var showsOnlyMeetings = false
    /// 0 is no reminder.
    var reminderMinutes = 5
    var remindsOnlyMeetings = true
    var showsCountdown = true

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case hiddenCalendars = "calendarHidden"
        case span = "calendarSpan"
        case showsAllDay = "calendarAllDay"
        case showsOnlyMeetings = "calendarOnlyMeetings"
        case reminderMinutes = "calendarReminder"
        case remindsOnlyMeetings = "calendarRemindMeetings"
        case showsCountdown = "calendarCountdown"
    }
}

@Observable
public final class CalendarDroplet: Droplet {
    /// A month needs a taller card.
    public var info: DropletInfo {
        DropletInfo(
            id: "calendar", name: "Calendar", symbol: "calendar",
            summary: "Your day, week or month, and meetings ready to join.", placement: .widget,
            units: settings.span == .month ? 4 : 2, wideUnits: settings.span == .month ? 3 : 2)
    }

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
    /// What comes next, for the day view, the countdown and the reminders.
    private(set) var events: [Event] = []
    /// Everything in the week or month on the card.
    private(set) var shown: [Event] = []
    /// The day picked on the card. Without one it is today.
    private(set) var pickedDay: Date?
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
        load()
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
        (events, shown, pickedDay) = ([], [], nil)
    }

    public func makeView() -> AnyView { AnyView(CalendarWidget(droplet: self)) }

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

    var day: Date { pickedDay ?? now }

    func pick(_ day: Date?) {
        guard day != pickedDay else { return }
        pickedDay = day
        loadShown()
    }

    /// Goes to the next or the last week or month.
    func turn(by count: Int) {
        pick(Calendar.current.date(byAdding: settings.span == .month ? .month : .weekOfYear, value: count, to: day))
    }

    func show(_ span: CalendarSpan) {
        settings.span = span
        pickedDay = nil
        loadShown()
    }

    func events(on day: Date) -> [Event] { Self.events(shown, on: day) }

    static func events(_ events: [Event], on day: Date, calendar: Calendar = .current) -> [Event] {
        guard let range = calendar.dateInterval(of: .day, for: day) else { return [] }
        // An event that ends at midnight is not part of the next day.
        return events.filter { $0.start < range.end && ($0.end > range.start || $0.start >= range.start) }
    }

    /// The days on the card, always in whole weeks.
    static func days(of span: CalendarSpan, around day: Date, calendar: Calendar = .current) -> [Date] {
        guard span != .day, let part = calendar.dateInterval(of: span == .month ? .month : .weekOfYear, for: day),
            let first = calendar.dateInterval(of: .weekOfYear, for: part.start)?.start
        else { return [calendar.startOfDay(for: day)] }
        var days: [Date] = []
        while let next = calendar.date(byAdding: .day, value: days.count, to: first),
            next < part.end || !days.count.isMultiple(of: 7)
        {
            days.append(next)
        }
        return days
    }

    func load() {
        now = .now
        loadedAt = now
        guard let end = Calendar.current.date(byAdding: .day, value: 7, to: Calendar.current.startOfDay(for: now))
        else { return }
        let next = Array(find(from: now, to: end).prefix(20))
        if events != next { events = next }
        loadShown()
        remind()
    }

    private func loadShown() {
        let days = Self.days(of: settings.span, around: day)
        guard settings.span != .day, let first = days.first, let last = days.last,
            let end = Calendar.current.date(byAdding: .day, value: 1, to: last)
        else {
            shown = []
            return
        }
        let found = find(from: first, to: end)
        if shown != found { shown = found }
    }

    private func find(from start: Date, to end: Date) -> [Event] {
        guard let store else {
            let today = Calendar.current.startOfDay(for: .now)
            func event(_ day: Int, _ hour: Double, _ title: String, _ color: Color, _ isMeeting: Bool = false) -> Event
            {
                let begin = today.addingTimeInterval((Double(day) * 24 + hour) * 3600)
                return Event(
                    id: title, title: title, start: begin, end: begin + 3600, isAllDay: false, color: color,
                    meeting: isMeeting ? URL(string: "https://meet.google.com/abc-defg-hij") : nil)
            }
            let hour = Date.now.timeIntervalSince(today) / 3600
            return [
                event(-9, 10, "Budget", .orange), event(-2, 10, "Dentist", .blue),
                event(0, hour - 0.4, "Design review", .green, true), event(0, hour + 2, "Team sync", .red),
                event(1, 11, "Lunch with Ada", .orange), event(1, 15, "Release check", .purple, true),
                event(6, 11, "Planning", .green),
            ].filter { $0.end > start && $0.start < end }
        }
        let calendars = store.calendars(for: .event).filter {
            !settings.hiddenCalendars.contains($0.calendarIdentifier)
        }
        // An empty list would mean every calendar.
        guard !calendars.isEmpty else { return [] }
        return store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: calendars))
            .filter { $0.status != .canceled && (settings.showsAllDay || !$0.isAllDay) }
            .sorted { $0.startDate < $1.startDate }
            .map { event in
                Event(
                    id: "\(event.eventIdentifier ?? "")\(event.startDate.timeIntervalSince1970)",
                    title: event.title ?? "Untitled", start: event.startDate, end: event.endDate,
                    isAllDay: event.isAllDay, color: Color(cgColor: event.calendar.cgColor),
                    meeting: MeetingLink.find(in: event.url, event.location, event.notes))
            }
            .filter { !settings.showsOnlyMeetings || $0.meeting != nil }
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
