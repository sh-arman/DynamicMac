@preconcurrency import EventKit
import SwiftUI

/// A new event, or a changed one, before the user saves it.
struct EventDraft: Identifiable, Equatable {
    let id = UUID()
    var title = ""
    var start: Date
    var end: Date
    var isAllDay = false
    var place = ""
    var notes = ""
    var calendarID = ""
    var repeats = EventRepeat.never
    /// The last day it can come back. Without one it never ends.
    var lastDay: Date?
    var alarm = EventAlarm.none
    var zone = TimeZone.current
    /// The event it changes. A repeating event is known only together with its old start.
    var original: CalendarDroplet.Event?

    /// The next full hour, or that hour on another day.
    init(on day: Date, now: Date = .now, calendar: Calendar = .current) {
        let hour = calendar.dateInterval(of: .hour, for: now)?.end ?? now
        start =
            calendar.isDate(day, inSameDayAs: now)
            ? hour
            : calendar.date(bySettingHour: calendar.component(.hour, from: hour), minute: 0, second: 0, of: day) ?? day
        end = start.addingTimeInterval(3600)
    }

    init(from start: Date) {
        self.start = start
        end = start.addingTimeInterval(3600)
    }

    init(_ event: CalendarDroplet.Event) {
        title = event.title
        start = event.start
        end = event.end
        isAllDay = event.isAllDay
        place = event.place ?? ""
        notes = event.notes ?? ""
        original = event
    }

    /// The event keeps its length when it moves.
    mutating func move(to date: Date) {
        end = date.addingTimeInterval(end.timeIntervalSince(start))
        start = date
    }

    /// Nine in the morning stays nine in the morning.
    mutating func change(to new: TimeZone) {
        (start, end) = (zone.sameClock(as: start, in: new), zone.sameClock(as: end, in: new))
        zone = new
    }

    /// What only the calendar on this Mac knows about the event.
    mutating func read(_ event: EKEvent) {
        repeats = EventRepeat(event.recurrenceRules)
        lastDay = event.recurrenceRules?.first?.recurrenceEnd?.endDate
        alarm = EventAlarm(event.alarms)
        zone = event.timeZone ?? .current
    }

    var isComplete: Bool { !title.allSatisfy(\.isWhitespace) && end >= start && !calendarID.isEmpty }
}

enum EventProblem: Error {
    case gone, noCalendar
    case refused(String)

    var text: String {
        switch self {
        case .gone: "This event has changed or is no longer in the calendar."
        case .noCalendar: "This calendar cannot be changed."
        case .refused(let reason): reason
        }
    }
}

/// Changes to the calendars on this Mac. Each one follows a click on Save or Delete.
extension CalendarDroplet {
    public var canWrite: Bool { access == .granted && !writableCalendars.isEmpty }

    /// Without the hidden ones, where a new event would seem to be lost.
    var writableCalendars: [EKCalendar] {
        (store?.calendars(for: .event) ?? [])
            .filter { $0.allowsContentModifications && !settings.hiddenCalendars.contains($0.calendarIdentifier) }
            .sorted { $0.title < $1.title }
    }

    public func addEvent() { write(EventDraft(on: now)) }

    func write(_ draft: EventDraft) {
        var draft = draft
        let ids = writableCalendars.map(\.calendarIdentifier)
        let old = draft.original.flatMap(find)
        if let old { draft.read(old) }
        let usual = (old?.calendar ?? store?.defaultCalendarForNewEvents)?.calendarIdentifier
        draft.calendarID = usual.flatMap { ids.contains($0) ? $0 : nil } ?? ids.first ?? ""
        self.draft = draft
    }

    func save(_ draft: EventDraft, laterToo: Bool) throws(EventProblem) {
        guard let store else { throw .noCalendar }
        guard let calendar = writableCalendars.first(where: { $0.calendarIdentifier == draft.calendarID }) else {
            throw .noCalendar
        }
        let event: EKEvent
        if let original = draft.original {
            guard let old = find(original), original.isEditable else { throw .gone }
            event = old
        } else {
            event = EKEvent(eventStore: store)
        }
        Self.fill(event, from: draft)
        if event.calendar != calendar { event.calendar = calendar }
        do {
            try store.save(event, span: laterToo ? .futureEvents : .thisEvent, commit: true)
        } catch {
            store.reset()
            throw .refused(error.localizedDescription)
        }
        load()
    }

    func delete(_ event: Event, laterToo: Bool) throws(EventProblem) {
        guard let store, event.isEditable, let old = find(event) else { throw .gone }
        do {
            try store.remove(old, span: laterToo ? .futureEvents : .thisEvent, commit: true)
        } catch {
            store.reset()
            throw .refused(error.localizedDescription)
        }
        load()
    }

    /// Changes only what the user changed, so that nothing else about the event gets lost.
    static func fill(_ event: EKEvent, from draft: EventDraft) {
        event.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        event.isAllDay = draft.isAllDay
        event.startDate = draft.start
        event.endDate = draft.end
        if draft.place != event.location ?? "" { event.location = draft.place.isEmpty ? nil : draft.place }
        if draft.notes != event.notes ?? "" { event.notes = draft.notes.isEmpty ? nil : draft.notes }
        var old = draft
        old.read(event)
        if !draft.isAllDay, draft.original == nil || draft.zone != old.zone { event.timeZone = draft.zone }
        if draft.repeats != old.repeats || draft.lastDay != old.lastDay, draft.repeats != .custom {
            event.recurrenceRules = draft.repeats.rule(until: draft.lastDay).map { [$0] }
        }
        if draft.alarm != old.alarm {
            switch draft.alarm {
            case .none: event.alarms = nil
            case .before(let minutes): event.alarms = [EKAlarm(relativeOffset: TimeInterval(-minutes * 60))]
            case .custom: break
            }
        }
    }

    /// Asked for only when someone looks at the event, as it takes a while for a whole month.
    struct Details {
        var guests: [String] = []
        var repeats = EventRepeat.never
        var alarm = EventAlarm.none
        var zone: TimeZone?
    }

    func details(of event: Event) -> Details {
        guard let found = find(event) else { return Details() }
        return Details(
            guests: (found.attendees ?? []).map { guest in
                let name = guest.name ?? guest.url.absoluteString.replacing("mailto:", with: "")
                let answer: String? =
                    switch guest.participantStatus {
                    case .accepted: "accepted"
                    case .declined: "declined"
                    case .tentative: "maybe"
                    case .pending: "no answer yet"
                    default: nil
                    }
                return answer.map { "\(name) (\($0))" } ?? name
            }, repeats: EventRepeat(found.recurrenceRules), alarm: EventAlarm(found.alarms),
            zone: found.isAllDay ? nil : found.timeZone)
    }

    /// All repeats of an event share one identifier, so this looks for the one at the same time.
    private func find(_ event: Event) -> EKEvent? {
        guard let store, let reference = event.reference else { return nil }
        let range = (event.start.addingTimeInterval(-1), event.start.addingTimeInterval(1))
        return store.events(matching: store.predicateForEvents(withStart: range.0, end: range.1, calendars: nil))
            .first { $0.eventIdentifier == reference && $0.startDate == event.start }
    }
}
