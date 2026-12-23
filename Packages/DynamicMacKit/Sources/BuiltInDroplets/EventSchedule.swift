@preconcurrency import EventKit

/// How often an event comes back, as far as the editor offers it.
nonisolated enum EventRepeat: String, CaseIterable, Identifiable {
    case never = "Never"
    case daily = "Every day"
    case weekly = "Every week"
    case fortnightly = "Every 2 weeks"
    case monthly = "Every month"
    case yearly = "Every year"
    /// A rule made elsewhere that has more to it. It stays as it is.
    case custom = "Custom"

    var id: Self { self }

    init(_ rules: [EKRecurrenceRule]?) {
        guard let rules, let rule = rules.first else {
            self = .never
            return
        }
        // The one day in these lists is the day of the event itself.
        let days = [
            rule.daysOfTheWeek?.count, rule.daysOfTheMonth?.count, rule.monthsOfTheYear?.count,
        ].compactMap(\.self)
        let isPlain =
            rules.count == 1 && days.allSatisfy { $0 <= 1 } && rule.setPositions == nil && rule.weeksOfTheYear == nil
            && rule.daysOfTheYear == nil && (rule.recurrenceEnd?.occurrenceCount ?? 0) == 0
            && !(rule.frequency == .monthly && rule.daysOfTheWeek != nil)
        self =
            switch (isPlain, rule.frequency, rule.interval) {
            case (true, .daily, 1): .daily
            case (true, .weekly, 1): .weekly
            case (true, .weekly, 2): .fortnightly
            case (true, .monthly, 1): .monthly
            case (true, .yearly, 1): .yearly
            default: .custom
            }
    }

    func rule(until last: Date?) -> EKRecurrenceRule? {
        let (frequency, interval): (EKRecurrenceFrequency, Int)
        switch self {
        case .never, .custom: return nil
        case .daily: (frequency, interval) = (.daily, 1)
        case .weekly: (frequency, interval) = (.weekly, 1)
        case .fortnightly: (frequency, interval) = (.weekly, 2)
        case .monthly: (frequency, interval) = (.monthly, 1)
        case .yearly: (frequency, interval) = (.yearly, 1)
        }
        return EKRecurrenceRule(
            recurrenceWith: frequency, interval: interval, end: last.map { EKRecurrenceEnd(end: $0) })
    }
}

/// When the Mac's own calendar reminds of an event.
nonisolated enum EventAlarm: Hashable {
    case none
    /// In minutes. Less than zero is after the start, which only makes sense for a whole day.
    case before(Int)
    /// Several alarms, or one at a place. They stay as they are.
    case custom

    init(_ alarms: [EKAlarm]?) {
        guard let alarms, let alarm = alarms.first else {
            self = .none
            return
        }
        self =
            alarms.count == 1 && alarm.absoluteDate == nil && alarm.structuredLocation == nil
            ? .before(Int(-alarm.relativeOffset / 60)) : .custom
    }

    static func choices(isAllDay: Bool) -> [EventAlarm] {
        [.none] + (isAllDay ? [-540, 900, 9540] : [0, 5, 10, 15, 30, 60, 1440]).map(EventAlarm.before)
    }

    func text(isAllDay: Bool) -> String {
        switch self {
        case .none: return "None"
        case .custom: return "Custom"
        case .before(0): return "At the start"
        case .before(-540) where isAllDay: return "On the day at 9:00"
        case .before(900) where isAllDay: return "The day before at 9:00"
        case .before(9540) where isAllDay: return "A week before at 9:00"
        case .before(let minutes):
            let length = Duration.seconds(abs(minutes) * 60)
                .formatted(.units(allowed: [.weeks, .days, .hours, .minutes], width: .wide))
            return "\(length) \(minutes < 0 ? "after the start" : "before")"
        }
    }
}

extension TimeZone {
    /// "New York (EST)"
    var label: String {
        let city = identifier.split(separator: "/").last.map { String($0).replacing("_", with: " ") } ?? identifier
        return "\(city) (\(abbreviation() ?? "GMT"))"
    }

    /// The moment at which the clocks in `other` show what they show here at `date`.
    func sameClock(as date: Date, in other: TimeZone) -> Date {
        date.addingTimeInterval(TimeInterval(secondsFromGMT(for: date) - other.secondsFromGMT(for: date)))
    }
}
