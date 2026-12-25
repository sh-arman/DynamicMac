import AppKit
import DesignSystem
import DropletKit
import SwiftUI

struct JoinButton: View {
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

struct EventNotice: View {
    @Environment(\.showsNoticePreview) private var showsPreview
    let event: CalendarDroplet.Event

    var body: some View {
        HStack(spacing: Spacing.medium) {
            Capsule().fill(event.color).frame(width: 4, height: 38)
            VStack(alignment: .leading, spacing: Spacing.hair) {
                Text(showsPreview ? event.title : NoticeKind.meeting.summary()).font(.headline).lineLimit(1)
                Text("Starts \(event.start, format: .relative(presentation: .numeric))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if let meeting = event.meeting { JoinButton(meeting: meeting) }
        }
    }
}

struct CalendarWidget: View {
    let droplet: CalendarDroplet

    private var span: CalendarSpan { droplet.settings.span }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.snug) {
            WidgetHeader(info: droplet.info, open: ("Open Calendar", { droplet.open() })) {
                if droplet.isReady { SpanPicker(span: span, select: droplet.show) }
            }
            if droplet.isWaiting, let account = droplet.connected.first {
                waiting(for: account, droplet.problems[account.id])
            } else if droplet.isReady {
                if span == .day { dayView } else { DaysView(droplet: droplet) }
            } else {
                today("Your next events and meetings") {}
                ConnectMenu(droplet: droplet)
            }
        }
        // The next look starts at today again.
        .onDisappear { droplet.pick(nil) }
    }

    private func waiting(for account: OnlineAccount, _ problem: OnlineError?) -> some View {
        today(problem?.text(account.provider.name) ?? "Checking your calendar…") {
            if [.signedOut, .notAllowed].contains(problem) {
                Button("Connect") { Task { await droplet.online.signIn(to: account.provider) } }
            }
        }
    }

    @ViewBuilder private var dayView: some View {
        let next = droplet.events.filter { $0.end > droplet.now }
        let left = CalendarDroplet.events(next, on: droplet.now)
        if !left.isEmpty {
            EventList(events: left, now: droplet.now)
        } else if let first = next.first {
            VStack(alignment: .leading, spacing: Spacing.snug) {
                Text("Nothing more today. Next:").font(.detail).foregroundStyle(.secondary)
                EventRow(event: first, now: droplet.now)
            }
        } else {
            today("Nothing in the next 7 days") {}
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

/// Switches between day, week and month.
private struct SpanPicker: View {
    let span: CalendarSpan
    let select: (CalendarSpan) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(CalendarSpan.allCases) { item in
                Button {
                    select(item)
                } label: {
                    Text(item.rawValue.prefix(1))
                        .font(.badge)
                        .foregroundStyle(item == span ? .primary : .secondary)
                        .frame(width: 22, height: 18)
                        .background(.primary.opacity(item == span ? 0.2 : 0), in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .help(item.rawValue)
                .accessibilityLabel(item.rawValue)
                .accessibilityAddTraits(item == span ? .isSelected : [])
            }
        }
        .background(.primary.opacity(0.07), in: .capsule)
    }
}

/// A week or a month, and the events of the picked day.
private struct DaysView: View {
    let droplet: CalendarDroplet

    var body: some View {
        GeometryReader { proxy in
            // Where the island is too low for a month, the card shows the week of the picked day.
            let isMonth = droplet.settings.span == .month && proxy.size.height > 120
            let layout =
                isMonth && proxy.size.width > 340
                ? AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.card))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.snug))
            layout {
                if isMonth { month } else { week }
                events.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    private var week: some View {
        HStack(spacing: 0) {
            ForEach(CalendarDroplet.days(of: .week, around: droplet.day), id: \.self) { day in
                VStack(spacing: 1) {
                    weekday(day)
                    cell(day)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var month: some View {
        let days = CalendarDroplet.days(of: .month, around: droplet.day)
        return VStack(spacing: Spacing.tiny) {
            HStack(spacing: 0) {
                Text(droplet.day, format: .dateTime.month(.wide).year()).font(.detail).padding(.leading, Spacing.tiny)
                Spacer(minLength: 0)
                if !Calendar.current.isDate(droplet.day, equalTo: droplet.now, toGranularity: .month) {
                    Button("Today") { droplet.pick(nil) }
                        .buttonStyle(.plain).font(.badge).foregroundStyle(.red).fixedSize()
                        .help("Back to today")
                }
                turnButton("Last Month", "chevron.left", -1)
                turnButton("Next Month", "chevron.right", 1)
            }
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow { ForEach(days.prefix(7), id: \.self) { weekday($0).frame(maxWidth: .infinity) } }
                ForEach(0..<days.count / 7, id: \.self) { row in
                    GridRow {
                        ForEach(days[row * 7..<row * 7 + 7], id: \.self) { cell($0).frame(maxWidth: .infinity) }
                    }
                }
            }
        }
        .frame(maxWidth: 230)
    }

    @ViewBuilder private var events: some View {
        let isToday = Calendar.current.isDateInToday(droplet.day)
        let all = droplet.events(on: droplet.day)
        // What is over makes room for what comes next.
        let events = isToday ? all.filter { $0.end > droplet.now } + all.filter { $0.end <= droplet.now } : all
        if !events.isEmpty {
            EventList(events: events, now: droplet.now)
        } else if isToday, let next = droplet.events.first(where: { $0.end > droplet.now }) {
            ViewThatFits(in: .vertical) {
                VStack(alignment: .leading, spacing: Spacing.tiny) {
                    Text("Nothing today. Next:").font(.badge).foregroundStyle(.secondary)
                    EventRow(event: next, now: droplet.now)
                }
                EventRow(event: next, now: droplet.now)
            }
        } else {
            Text(isToday ? "Nothing in the next 7 days" : "Nothing on this day")
                .font(.detail).foregroundStyle(.secondary)
        }
    }

    private func turnButton(_ title: String, _ symbol: String, _ count: Int) -> some View {
        Button {
            droplet.turn(by: count)
        } label: {
            Image(systemName: symbol).font(.badge).foregroundStyle(.secondary)
                .frame(width: 24, height: 18).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }

    private func weekday(_ day: Date) -> some View {
        Text(day, format: .dateTime.weekday(.narrow)).font(.system(size: 10, weight: .medium))
            .foregroundStyle(.tertiary).accessibilityHidden(true)
    }

    private func cell(_ day: Date) -> some View {
        let events = droplet.events(on: day)
        return DayCell(
            day: day, colors: events.prefix(3).map(\.color), count: events.count,
            isPicked: Calendar.current.isDate(day, inSameDayAs: droplet.day),
            isOutside: droplet.settings.span == .month
                && !Calendar.current.isDate(day, equalTo: droplet.day, toGranularity: .month)
        ) { droplet.pick(day) }
    }
}

private struct DayCell: View {
    let day: Date
    let colors: [Color]
    let count: Int
    let isPicked: Bool
    let isOutside: Bool
    let pick: () -> Void

    private var isToday: Bool { Calendar.current.isDateInToday(day) }

    var body: some View {
        Button(action: pick) {
            Text(day, format: .dateTime.day())
                .font(.system(size: 11, weight: isPicked || isToday ? .bold : .medium))
                .monospacedDigit()
                .foregroundStyle(
                    isPicked && isToday
                        ? AnyShapeStyle(.white) : isToday ? AnyShapeStyle(.red) : AnyShapeStyle(.primary)
                )
                .opacity(isOutside ? 0.35 : 1)
                .frame(minWidth: 18, maxWidth: 22, minHeight: 22, maxHeight: 22)
                .background(
                    isPicked
                        ? (isToday ? AnyShapeStyle(.red) : AnyShapeStyle(.primary.opacity(0.2)))
                        : AnyShapeStyle(.clear),
                    in: .circle
                )
                .overlay(alignment: .bottom) {
                    HStack(spacing: 2) {
                        ForEach(colors.indices, id: \.self) {
                            Circle().fill(isPicked && isToday ? .white : colors[$0]).frame(width: 3, height: 3)
                        }
                    }
                    .offset(y: isPicked ? -2 : 1)
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityValue(count == 0 ? "" : count == 1 ? "1 event" : "\(count) events")
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}

/// As many events as there is room for, and how many more there are.
private struct EventList: View {
    let events: [CalendarDroplet.Event]
    let now: Date

    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach((1...min(events.count, 5)).reversed(), id: \.self) { count in
                VStack(alignment: .leading, spacing: Spacing.snug) {
                    ForEach(events.prefix(count)) { EventRow(event: $0, now: now) }
                    if events.count > count {
                        Text("\(events.count - count) more").font(.badge).foregroundStyle(.secondary)
                    }
                }
            }
            EventRow(event: events[0], now: now)
        }
    }
}

private struct EventRow: View {
    let event: CalendarDroplet.Event
    let now: Date

    private var isNow: Bool { !event.isAllDay && event.start <= now && event.end > now }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.tiny) {
            HStack(spacing: Spacing.small) {
                Capsule().fill(event.color).frame(width: 3, height: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(event.title).font(.cardTitle).lineLimit(1)
                    Text(time).font(.detail).monospacedDigit()
                        .foregroundStyle(isNow ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary)).lineLimit(1)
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
