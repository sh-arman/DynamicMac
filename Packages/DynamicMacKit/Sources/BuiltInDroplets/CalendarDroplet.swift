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
    /// Whether the calendars of this Mac are connected. The permission alone, which macOS remembers from an earlier copy,
    /// connects nothing.
    var usesMac = false
    var hiddenCalendars: Set<String> = []
    var span = CalendarSpan.day
    /// What the calendar window shows.
    public var boardSpan = BoardSpan.week
    var showsAllDay = false
    var showsOnlyMeetings = false
    /// 0 is no reminder.
    var reminderMinutes = 5
    var remindsOnlyMeetings = true
    var showsCountdown = true

    public init() {}

    /// A reset leaves the connection alone.
    public var restored: Self {
        var result = Self()
        result.usesMac = usesMac
        return result
    }

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case usesMac = "calendarUseMac"
        case hiddenCalendars = "calendarHidden"
        case span = "calendarSpan"
        case boardSpan = "calendarBoardSpan"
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
            units: settings.span == .month ? 8 : 4, wideUnits: settings.span == .month ? 6 : 4)
    }

    struct Event: Identifiable, Equatable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let isAllDay: Bool
        let color: Color
        let meeting: URL?
        var place: String?
        var notes: String?
        var calendar: String?
        /// How macOS finds the event again. Only events on this Mac have one.
        var reference: String?
        var isRepeating = false
        /// Whether this app may change it. An event with guests is not one of them, as macOS would write to the guests.
        var isEditable = false
    }

    struct Source: Identifiable {
        let id: String
        let name: String
        let calendars: [(id: String, name: String, color: Color)]
    }

    /// The events of one account in one stretch of time.
    private struct Page {
        let account: OnlineAccount
        let range: DateInterval
        let events: [Event]
        var checkedAt = Date.now
    }

    public let settings: CalendarSettings
    let online: OnlineAccounts
    private(set) var problems: [String: OnlineError] = [:]
    private var pages: [Page] = []
    private(set) var access = Automation.Access.undecided
    /// What comes next, for the day view, the countdown and the reminders.
    private(set) var events: [Event] = []
    /// Everything in the week or month on the card.
    private(set) var shown: [Event] = []
    /// The days in the calendar window, while it is open, and everything in them.
    private(set) var boardDays: DateInterval?
    private(set) var board: [Event] = []
    /// The event that is being written in the calendar window.
    var draft: EventDraft?
    /// The day picked on the card. Without one it is today.
    private(set) var pickedDay: Date?
    private(set) var now = Date.now
    @ObservationIgnored private(set) var store: EKEventStore?
    @ObservationIgnored private var observer: (any NSObjectProtocol)?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var onlineTask: Task<Void, Never>?
    @ObservationIgnored private var pace = Pace.full
    @ObservationIgnored private var isOn = false
    private(set) var loadedAt = Date.distantPast
    @ObservationIgnored private var reminded: Set<String> = []
    @ObservationIgnored private let openWindow: () -> Void
    @ObservationIgnored private let present: (IslandNotice) -> Void

    public init(
        defaults: UserDefaults, online: OnlineAccounts, openWindow: @escaping () -> Void = {},
        present: @escaping (IslandNotice) -> Void
    ) {
        self.openWindow = openWindow
        settings = CalendarSettings(defaults: defaults)
        self.online = online
        self.present = present
        online.changes.append { [weak self] in self?.accountsChanged() }
    }

    /// The Google and Microsoft accounts whose events are shown.
    var connected: [OnlineAccount] { online.connected.filter { !settings.hiddenCalendars.contains($0.id) } }

    /// Whether the calendars of this Mac are connected and macOS allows it.
    var showsMac: Bool { settings.usesMac && access == .granted }

    /// Whether there is a calendar to show, on this Mac or online.
    var isReady: Bool { showsMac || !connected.isEmpty }

    /// `nil` before the first answer.
    func checkedAt(_ account: OnlineAccount) -> Date? { pages.last { $0.account == account }?.checkedAt }

    /// Without a calendar on this Mac, an account that has not answered yet leaves nothing to show.
    var isWaiting: Bool { !showsMac && connected.allSatisfy { checkedAt($0) == nil } }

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
        isOn = true
        readAccess()
        if showsMac, observer == nil {
            let store = EKEventStore()
            self.store = store
            observer = NotificationCenter.default.addObserver(
                forName: .EKEventStoreChanged, object: store, queue: .main
            ) { [weak self] _ in MainActor.assumeIsolated { self?.load() } }
            loadedAt = .distantPast
        }
        run()
    }

    private func run() {
        task?.cancel()
        guard isReady else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .seconds(30), tolerance: .seconds(3))
            }
        }
    }

    public func setPace(_ pace: Pace) { self.pace = pace }

    public func setAwake(_ isAwake: Bool) {
        task?.cancel()
        onlineTask?.cancel()
        if isAwake, isOn { run() }
    }

    public func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        task?.cancel()
        onlineTask?.cancel()
        isOn = false
        (pages, problems) = ([], [:])
        (observer, task, store) = (nil, nil, nil)
        loadedAt = .distantPast
        (events, shown, board, pickedDay, draft) = ([], [], [], nil, nil)
    }

    public func makeView() -> AnyView { AnyView(CalendarWidget(droplet: self)) }

    func requestAccess() async {
        settings.usesMac = true
        _ = try? await EKEventStore().requestFullAccessToEvents()
        start()
    }

    /// Asks macOS once, and leads to System Settings after a no.
    func connectMac() {
        settings.usesMac = true
        readAccess()
        if access == .denied { Self.openPrivacySettings() } else { Task { await requestAccess() } }
    }

    func disconnectMac() {
        settings.usesMac = false
        if let observer { NotificationCenter.default.removeObserver(observer) }
        (observer, store, draft) = (nil, nil, nil)
        guard isOn else { return }
        run()
        load()
    }

    func open() { openWindow() }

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
        if Date.now.timeIntervalSince(loadedAt) > pace.pick(300, easy: 900, saving: 900) {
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
        refreshOnline()
    }

    /// Goes to the next or the last week or month.
    func turn(by count: Int) {
        pick(Calendar.current.date(byAdding: settings.span == .month ? .month : .weekOfYear, value: count, to: day))
    }

    func show(_ span: CalendarSpan) {
        settings.span = span
        pickedDay = nil
        loadShown()
        refreshOnline()
    }

    func events(on day: Date) -> [Event] { Self.events(shown, on: day) }
    func board(on day: Date) -> [Event] { Self.events(board, on: day) }

    static func events(_ events: [Event], on day: Date, calendar: Calendar = .current) -> [Event] {
        guard let range = calendar.dateInterval(of: .day, for: day) else { return [] }
        // An event that ends at midnight is not part of the next day.
        return events.filter { $0.start < range.end && ($0.end > range.start || $0.start >= range.start) }
    }

    /// The days on the card, always in whole weeks.
    nonisolated static func days(of span: CalendarSpan, around day: Date, calendar: Calendar = .current) -> [Date] {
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
        update()
        refreshOnline()
    }

    private func update() {
        let next = Array(find(in: comingDays).filter { $0.end > now }.prefix(20))
        if events != next { events = next }
        loadShown()
        loadBoard()
        remind()
    }

    /// Keeps the events of these days up to date, until the calendar window closes or shows others.
    func look(at days: DateInterval?) {
        guard days != boardDays else { return }
        boardDays = days
        loadBoard()
        refreshOnline()
    }

    private func loadBoard() {
        let found = boardDays.map { find(in: $0, all: true) } ?? []
        if board != found { board = found }
    }

    /// Everything within a year that has these words. The online accounts are searched only in what is loaded.
    func search(_ text: String) -> [Event] {
        let words = text.split(whereSeparator: \.isWhitespace)
        let calendar = Calendar.current
        guard !words.isEmpty, let start = calendar.date(byAdding: .year, value: -1, to: now),
            let end = calendar.date(byAdding: .year, value: 1, to: now)
        else { return [] }
        let found = Self.merged(findOnMac(from: start, to: end, all: true), onlineEvents(all: true) { _ in true })
        return found.filter { event in
            let content = [event.title, event.place, event.notes].compactMap(\.self).joined(separator: " ")
            return words.allSatisfy { content.localizedStandardContains($0) }
        }
    }

    private var comingDays: DateInterval {
        let start = Calendar.current.startOfDay(for: now)
        return DateInterval(start: start, end: Calendar.current.date(byAdding: .day, value: 7, to: start) ?? start)
    }

    /// The week or month on the card.
    private var shownDays: DateInterval? {
        let days = Self.days(of: settings.span, around: day)
        guard settings.span != .day, let first = days.first, let last = days.last,
            let end = Calendar.current.date(byAdding: .day, value: 1, to: last)
        else { return nil }
        return DateInterval(start: first, end: end)
    }

    private func loadShown() {
        let found = shownDays.map { find(in: $0) } ?? []
        if shown != found { shown = found }
    }

    /// The settings for the card leave some events out. `all` brings them back, for the calendar window.
    private func find(in range: DateInterval, all: Bool = false) -> [Event] {
        let online = onlineEvents(all: all) { $0 == range }
        let local = findOnMac(from: range.start, to: range.end, all: all)
        return online.isEmpty ? local : Self.merged(local, online)
    }

    private func onlineEvents(all: Bool, in isWanted: (DateInterval) -> Bool) -> [Event] {
        var ids: Set<String> = []
        return pages.filter { isWanted($0.range) && connected.contains($0.account) }.flatMap(\.events)
            .filter { ids.insert($0.id).inserted && isShown($0, all: all) }
    }

    private func isShown(_ event: Event, all: Bool) -> Bool {
        all || (settings.showsAllDay || !event.isAllDay) && (!settings.showsOnlyMeetings || event.meeting != nil)
    }

    /// An event that is in the calendar of this Mac and also in an online account counts once.
    static func merged(_ first: [Event], _ second: [Event]) -> [Event] {
        nonisolated struct Key: Hashable { let title: String, start: Date }
        let known = Set(first.map { Key(title: $0.title, start: $0.start) })
        return (first + second.filter { !known.contains(Key(title: $0.title, start: $0.start)) })
            .sorted { $0.start < $1.start }
    }

    private func findOnMac(from start: Date, to end: Date, all: Bool = false) -> [Event] {
        guard let store else { return [] }
        let calendars = store.calendars(for: .event).filter {
            !settings.hiddenCalendars.contains($0.calendarIdentifier)
        }
        // An empty list would mean every calendar.
        guard !calendars.isEmpty else { return [] }
        return store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: calendars))
            .filter { $0.status != .canceled }
            .sorted { $0.startDate < $1.startDate }
            .map(Event.init)
            .filter { isShown($0, all: all) }
    }

    // MARK: Google and Microsoft

    private func accountsChanged() {
        guard isOn else { return }
        problems = [:]
        pages.removeAll { !online.connected.contains($0.account) }
        run()
        load()
    }

    /// Paging quickly through months asks only for the last one.
    private func refreshOnline() {
        onlineTask?.cancel()
        guard isOn, !connected.isEmpty else { return }
        onlineTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            await self?.loadOnline()
        }
    }

    private func loadOnline() async {
        let ranges = [comingDays] + [shownDays, boardDays].compactMap(\.self)
        for account in connected {
            for range in ranges {
                let old = pages.first { $0.account == account && $0.range == range }
                if let old, -old.checkedAt.timeIntervalSinceNow < 240 { continue }
                guard !Task.isCancelled else { return }
                do {
                    let found = try await online.ask(account) { try await $0.events($1, in: range) }
                    guard !Task.isCancelled else { return }
                    pages.removeAll { $0.account == account && $0.range == range }
                    pages.append(Page(account: account, range: range, events: found.map { Event($0, of: account) }))
                    problems[account.id] = nil
                } catch {
                    guard !Task.isCancelled else { return }
                    problems[account.id] = error as? OnlineError ?? .offline
                    break
                }
            }
        }
        pages.removeAll { !ranges.contains($0.range) || !connected.contains($0.account) }
        update()
    }

    private func remind() {
        for event in events where Self.isDue(event, now: now, settings: settings) && reminded.insert(event.id).inserted
        {
            let end = event.start.addingTimeInterval(300)
            present(
                IslandNotice(
                    kind: .meeting, duration: .seconds(15), expires: end, open: { [weak self] in self?.open() }
                ) {
                    AnyView(EventNotice(event: event))
                })
        }
    }

    static func isDue(_ event: Event, now: Date, settings: CalendarSettings) -> Bool {
        let left = event.start.timeIntervalSince(now)
        return settings.reminderMinutes > 0 && !event.isAllDay && left > 0
            && left <= Double(settings.reminderMinutes) * 60 && (event.meeting != nil || !settings.remindsOnlyMeetings)
    }

    func readAccess() {
        access =
            switch EKEventStore.authorizationStatus(for: .event) {
            case .fullAccess: .granted
            case .notDetermined: .undecided
            default: .denied
            }
    }
}

extension CalendarDroplet.Event {
    init(_ event: EKEvent) {
        self.init(
            id: "\(event.eventIdentifier ?? "")\(event.startDate.timeIntervalSince1970)",
            title: event.title ?? "Untitled", start: event.startDate, end: event.endDate, isAllDay: event.isAllDay,
            color: Color(cgColor: event.calendar.cgColor),
            meeting: MeetingLink.find(in: event.url, event.location, event.notes), place: event.location,
            notes: event.notes, calendar: event.calendar.title, reference: event.eventIdentifier,
            isRepeating: event.hasRecurrenceRules,
            isEditable: event.calendar.allowsContentModifications && !event.hasAttendees)
    }

    init(_ event: OnlineEvent, of account: OnlineAccount) {
        self.init(
            id: "\(account.id) \(event.id)", title: event.title, start: event.start, end: event.end,
            isAllDay: event.isAllDay, color: account.provider.tint, meeting: event.meeting, calendar: account.address)
    }
}

extension OnlineProvider {
    var tint: Color { self == .gmail ? .blue : .cyan }
}
