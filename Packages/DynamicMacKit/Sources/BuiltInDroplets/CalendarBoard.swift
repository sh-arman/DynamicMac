import DesignSystem
import DropletKit
import SwiftUI

public nonisolated enum BoardSpan: String, Codable, CaseIterable, Identifiable, Sendable {
    case day = "Day"
    case week = "Week"
    case month = "Month"
    case agenda = "Agenda"

    public var id: Self { self }

    static let agendaDays = 30

    func days(around day: Date, calendar: Calendar = .current) -> [Date] {
        switch self {
        case .day: CalendarDroplet.days(of: .day, around: day, calendar: calendar)
        case .week: CalendarDroplet.days(of: .week, around: day, calendar: calendar)
        case .month: CalendarDroplet.days(of: .month, around: day, calendar: calendar)
        case .agenda:
            (0..<Self.agendaDays).compactMap {
                calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: day))
            }
        }
    }

    func turn(_ day: Date, by count: Int, calendar: Calendar = .current) -> Date {
        let (unit, value): (Calendar.Component, Int) =
            switch self {
            case .day: (.day, 1)
            case .week: (.weekOfYear, 1)
            case .month: (.month, 1)
            case .agenda: (.day, Self.agendaDays)
            }
        return calendar.date(byAdding: unit, value: value * count, to: day) ?? day
    }
}

/// The whole calendar, in the main window.
public struct CalendarBoard: View {
    private let droplet: CalendarDroplet
    private let showOptions: () -> Void
    @State private var showsConnections = false
    @State private var day = Date.now
    @State private var query = ""
    @State private var results: [CalendarDroplet.Event]?
    @State private var isChoosing = false

    public init(droplet: CalendarDroplet, showOptions: @escaping () -> Void) {
        self.droplet = droplet
        self.showOptions = showOptions
    }

    private var span: BoardSpan { droplet.settings.boardSpan }
    private var days: [Date] { span.days(around: day) }

    public var body: some View {
        @Bindable var droplet = droplet
        VStack(alignment: .leading, spacing: Spacing.medium) {
            if droplet.isReady {
                toolbar
                if showsConnections { connections }
                if let next { NextMeeting(event: next, now: droplet.now) }
                content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .cardSurface(radius: Radius.widget)
                notes
            } else {
                connections
                EmptyMessage(
                    "No calendar connected",
                    detail: "Connect one above to see your days here. Events are added to calendars on this Mac.",
                    symbol: "calendar")
            }
        }
        .onChange(of: days, initial: true) { look() }
        .onDisappear { droplet.look(at: nil) }
        .onChange(of: droplet.settings.hiddenCalendars) { droplet.load() }
        .task(id: Search(text: query, loadedAt: droplet.loadedAt)) {
            // Waits for the end of a word.
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            results = query.allSatisfy(\.isWhitespace) ? nil : droplet.search(query)
        }
        .sheet(item: $droplet.draft) { EventEditor(droplet: droplet, draft: $0) }
    }

    private struct Search: Equatable { let text: String, loadedAt: Date }

    private func look() {
        guard let first = days.first, let last = days.last,
            let end = Calendar.current.date(byAdding: .day, value: 1, to: last)
        else { return }
        droplet.look(at: DateInterval(start: first, end: end))
    }

    /// The next meeting of today, or the one that is on now.
    private var next: CalendarDroplet.Event? {
        droplet.events.first { !$0.isAllDay && $0.end > droplet.now && Calendar.current.isDateInToday($0.start) }
    }

    private var toolbar: some View {
        HStack(spacing: Spacing.small) {
            Text(title).font(.title3.weight(.semibold)).lineLimit(1).layoutPriority(1)
            Spacer(minLength: 0)
            TextField("Search events", text: $query)
                .textFieldStyle(.roundedBorder).frame(minWidth: 90, maxWidth: 220)
            HStack(spacing: 0) {
                IconButton("Back", symbol: "chevron.left") { day = span.turn(day, by: -1) }
                Button("Today") { day = .now }.quietButton().controlSize(.small).fixedSize()
                IconButton("Forward", symbol: "chevron.right") { day = span.turn(day, by: 1) }
            }
            Picker("View", selection: Bindable(droplet.settings).boardSpan) {
                ForEach(BoardSpan.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            IconButton(
                "Connections", symbol: hasProblem ? "exclamationmark.triangle" : "link", isSelected: showsConnections
            ) { showsConnections.toggle() }
            IconButton("Choose Calendars", symbol: "line.3.horizontal.decrease") { isChoosing = true }
                .popover(isPresented: $isChoosing) { CalendarChooser(droplet: droplet) }
            IconButton("New Event", symbol: "plus") { droplet.write(EventDraft(on: day)) }
                .disabled(!droplet.canWrite)
        }
    }

    private var hasProblem: Bool { droplet.connected.contains { droplet.problems[$0.id] != nil } }

    /// Each provider by itself, with its true state.
    private var connections: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            HStack(spacing: Spacing.medium) {
                MacCalendarCard(droplet: droplet, showOptions: showOptions)
                ForEach(OnlineProvider.allCases) { provider in
                    OnlineCard(
                        online: droplet.online, provider: provider, part: "Calendar",
                        isUsed: { droplet.connected.contains($0) },
                        status: { (droplet.checkedAt($0), droplet.problems[$0.id]) }, showOptions: showOptions)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            if let problem = droplet.online.problem { Text(problem).font(.callout).foregroundStyle(.orange) }
        }
    }

    private var title: String {
        switch span {
        case .day: day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        case .week, .month: day.formatted(.dateTime.month(.wide).year())
        case .agenda: "From \(day.formatted(.dateTime.day().month(.abbreviated)))"
        }
    }

    @ViewBuilder private var content: some View {
        if let results {
            Agenda(
                droplet: droplet, events: results, days: Agenda.days(of: results), empty: "Nothing found",
                detail: "The search covers the last and the next year on this Mac.")
        } else {
            switch span {
            case .day, .week: Timeline(droplet: droplet, days: days)
            case .month:
                MonthGrid(droplet: droplet, days: days, day: day) { picked in
                    day = picked
                    droplet.settings.boardSpan = .day
                }
            case .agenda:
                Agenda(
                    droplet: droplet, events: droplet.board, days: days, empty: "Nothing planned",
                    detail: "There is nothing in these \(BoardSpan.agendaDays) days.")
            }
        }
    }

    /// What the user could otherwise take for a fault.
    @ViewBuilder private var notes: some View {
        let problems = droplet.connected.compactMap { account in
            droplet.problems[account.id].map { $0.text(account.provider.name) }
        }
        if let problem = problems.first {
            Text(problem).font(.detail).foregroundStyle(.orange)
        } else if !droplet.connected.isEmpty {
            Text("Google and Outlook events are shown here. To change them, use their own calendar.")
                .font(.detail).foregroundStyle(.secondary)
        }
    }
}

/// The calendars that macOS keeps, such as iCloud, Exchange and those on this Mac only.
private struct MacCalendarCard: View {
    let droplet: CalendarDroplet
    let showOptions: () -> Void

    var body: some View {
        ConnectionCard(name: "Apple Calendar", state: state, detail: detail) {
            switch droplet.access {
            case .granted:
                Button("Check Now") { droplet.checkAgain() }
                Button("Manage", action: showOptions)
            case .denied: Button("Allow…") { CalendarDroplet.openPrivacySettings() }
            case .undecided, .notRunning: Button("Connect") { Task { await droplet.requestAccess() } }
            }
        }
    }

    private var state: ConnectionState {
        switch droplet.access {
        case .granted: .connected
        case .denied: .problem("Not allowed")
        case .undecided, .notRunning: .off("Not connected")
        }
    }

    private var detail: String {
        switch droplet.access {
        case .granted:
            "\(droplet.sources.reduce(0) { $0 + $1.calendars.count }) calendars. Events can be added and changed."
        case .denied: "Turn on DynamicMac in System Settings, under Calendars."
        case .undecided, .notRunning: "Every calendar on this Mac, such as iCloud. macOS asks you once."
        }
    }
}

private struct NextMeeting: View {
    let event: CalendarDroplet.Event
    let now: Date

    var body: some View {
        HStack(spacing: Spacing.small) {
            Capsule().fill(event.color).frame(width: 4, height: 22)
            Text(event.title).font(.cardTitle).lineLimit(1)
            Text(time).font(.detail).foregroundStyle(event.start <= now ? .green : .secondary).lineLimit(1)
            Spacer(minLength: 0)
            if let meeting = event.meeting { JoinButton(meeting: meeting) }
        }
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, Spacing.small)
        .cardSurface()
    }

    private var time: String {
        let left = Duration.seconds(abs(event.start.timeIntervalSince(now)).rounded(.up))
        return event.start <= now
            ? "Until \(event.end.formatted(date: .omitted, time: .shortened))"
            : "Starts in \(left.formatted(.units(allowed: [.hours, .minutes], width: .wide)))"
    }
}

private struct CalendarChooser: View {
    let droplet: CalendarDroplet

    var body: some View {
        @Bindable var settings = droplet.settings
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.small) {
                ForEach(droplet.sources) { source in
                    Text(source.name).font(.detail).foregroundStyle(.secondary)
                    CalendarToggles(droplet: droplet, source: source)
                }
                if !droplet.online.connected.isEmpty {
                    Text("Online").font(.detail).foregroundStyle(.secondary)
                    ForEach(droplet.online.connected) { account in
                        Toggle(account.address, isOn: Set.isMissing(account.id, from: $settings.hiddenCalendars))
                    }
                }
            }
            .toggleStyle(.checkbox)
            .padding(Spacing.large)
        }
        .frame(minWidth: 220, maxHeight: 360)
    }
}

// MARK: Day and week

/// Where an event stands in the column of its day.
nonisolated struct TimelinePlace: Equatable {
    let id: String
    /// Hours since midnight.
    let top: Double
    let bottom: Double
    let lane: Int
    /// How many lanes the events that overlap here need.
    let lanes: Int

    /// Events at the same time stand side by side.
    static func places(
        _ events: [(id: String, start: Date, end: Date)], on day: Date, calendar: Calendar = .current
    ) -> [TimelinePlace] {
        guard let range = calendar.dateInterval(of: .day, for: day) else { return [] }
        // The clock and not the time since midnight, so that a day with 23 hours still fits its labels.
        func hour(_ date: Date) -> Double {
            if date <= range.start { return 0 }
            if date >= range.end { return 24 }
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            return Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
        }
        let spans = events.map { event in
            let top = min(hour(event.start), 23.5)
            // A short event still needs room for its title.
            return (id: event.id, top: top, bottom: max(hour(event.end), top + 0.5))
        }
        .sorted { ($0.top, $1.bottom) < ($1.top, $0.bottom) }

        var result: [TimelinePlace] = []
        var group: [(id: String, top: Double, bottom: Double, lane: Int)] = []
        var ends: [Double] = []
        func close() {
            result += group.map {
                TimelinePlace(id: $0.id, top: $0.top, bottom: $0.bottom, lane: $0.lane, lanes: ends.count)
            }
            (group, ends) = ([], [])
        }
        for span in spans {
            if let last = ends.max(), last <= span.top { close() }
            let lane = ends.firstIndex { $0 <= span.top } ?? ends.count
            if lane == ends.count { ends.append(span.bottom) } else { ends[lane] = span.bottom }
            group.append((span.id, span.top, span.bottom, lane))
        }
        close()
        return result
    }
}

private struct Timeline: View {
    let droplet: CalendarDroplet
    let days: [Date]

    private static let hour: CGFloat = 46
    private static let labels: CGFloat = 48

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                Color.clear.frame(width: Self.labels, height: 1)
                ForEach(days, id: \.self) { day in
                    VStack(spacing: Spacing.hair) {
                        if days.count > 1 { DayTitle(day: day) }
                        ForEach(droplet.board(on: day).filter(\.isAllDay).prefix(3)) { EventChip(droplet, $0) }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 1)
                }
            }
            .padding(.vertical, Spacing.snug)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    HStack(alignment: .top, spacing: 0) {
                        VStack(spacing: 0) {
                            ForEach(0..<24, id: \.self) { hour in
                                Text(Self.label(hour)).font(.caption).foregroundStyle(.secondary)
                                    .frame(width: Self.labels, height: Self.hour, alignment: .top)
                                    // The label stands beside its line.
                                    .offset(y: hour == 0 ? 0 : -7)
                                    .id(hour)
                            }
                        }
                        ForEach(days, id: \.self) { column($0) }
                    }
                }
                .onAppear { proxy.scrollTo(startHour, anchor: .top) }
            }
        }
        .padding(.trailing, Spacing.small)
    }

    /// The working day, or the hour before now.
    private var startHour: Int {
        days.contains(where: Calendar.current.isDateInToday)
            ? max(min(Calendar.current.component(.hour, from: droplet.now) - 1, 16), 0) : 8
    }

    private static func label(_ hour: Int) -> String {
        Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: hour))?
            .formatted(.dateTime.hour()) ?? ""
    }

    private func column(_ day: Date) -> some View {
        let events = droplet.board(on: day).filter { !$0.isAllDay }
        let places = TimelinePlace.places(events.map { ($0.id, $0.start, $0.end) }, on: day)
        return GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                ForEach(0..<24, id: \.self) { hour in
                    Rectangle().fill(.primary.opacity(0.08)).frame(height: 1).offset(y: CGFloat(hour) * Self.hour)
                }
                Color.clear.contentShape(.rect)
                    .gesture(SpatialTapGesture(count: 2).onEnded { add(on: day, at: $0.location.y) })
                    .accessibilityHidden(true)
                ForEach(places, id: \.id) { place in
                    if let event = events.first(where: { $0.id == place.id }) {
                        let width = (proxy.size.width - 2) / CGFloat(place.lanes)
                        EventChip(droplet, event, height: CGFloat(place.bottom - place.top) * Self.hour - 1)
                            .frame(width: max(width - 1, 1))
                            .offset(x: CGFloat(place.lane) * width + 1, y: CGFloat(place.top) * Self.hour + 1)
                    }
                }
                if Calendar.current.isDateInToday(day) {
                    let parts = Calendar.current.dateComponents([.hour, .minute], from: droplet.now)
                    let now = CGFloat(parts.hour ?? 0) + CGFloat(parts.minute ?? 0) / 60
                    Rectangle().fill(.red).frame(height: 1.5).offset(y: now * Self.hour).allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(maxWidth: .infinity).frame(height: 24 * Self.hour)
        .overlay(alignment: .leading) { Rectangle().fill(.primary.opacity(0.08)).frame(width: 1) }
    }

    private func add(on day: Date, at y: CGFloat) {
        guard droplet.canWrite else { return }
        // To the half hour above the click.
        let half = min(max(Int(y / Self.hour * 2), 0), 47)
        guard let start = Calendar.current.date(bySettingHour: half / 2, minute: half % 2 * 30, second: 0, of: day)
        else { return }
        droplet.write(EventDraft(from: start))
    }
}

private struct DayTitle: View {
    let day: Date

    var body: some View {
        let isToday = Calendar.current.isDateInToday(day)
        HStack(spacing: Spacing.tiny) {
            Text(day, format: .dateTime.weekday(.abbreviated)).foregroundStyle(.secondary)
            Text(day, format: .dateTime.day())
                .foregroundStyle(isToday ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .padding(.horizontal, 5).padding(.vertical, 1)
                .background(isToday ? AnyShapeStyle(.red) : AnyShapeStyle(.clear), in: .capsule)
        }
        .font(.detail)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Month

private struct MonthGrid: View {
    let droplet: CalendarDroplet
    let days: [Date]
    let day: Date
    let open: (Date) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(days.prefix(7), id: \.self) {
                    Text($0, format: .dateTime.weekday(.abbreviated)).font(.detail).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, Spacing.snug)
            GeometryReader { proxy in
                let height = proxy.size.height / CGFloat(max(days.count / 7, 1))
                VStack(spacing: 0) {
                    ForEach(0..<days.count / 7, id: \.self) { week in
                        HStack(spacing: 0) {
                            ForEach(days[week * 7..<week * 7 + 7], id: \.self) { cell($0, height: height) }
                        }
                        .frame(height: height)
                    }
                }
            }
        }
    }

    private func cell(_ date: Date, height: CGFloat) -> some View {
        let events = droplet.board(on: date)
        let room = max(Int((height - 24) / 18), 0)
        // The line that counts the rest takes the place of an event.
        let count = events.count > room ? max(room - 1, 0) : events.count
        return VStack(alignment: .leading, spacing: 1) {
            Button {
                open(date)
            } label: {
                Text(date, format: .dateTime.day()).font(.detail)
                    .foregroundStyle(
                        Calendar.current.isDateInToday(date) ? AnyShapeStyle(.white) : AnyShapeStyle(.primary)
                    )
                    .frame(minWidth: 20, minHeight: 18)
                    .background(
                        Calendar.current.isDateInToday(date) ? AnyShapeStyle(.red) : AnyShapeStyle(.clear), in: .capsule
                    )
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(date.formatted(.dateTime.weekday(.wide).day().month(.wide)))")
            ForEach(events.prefix(count)) { EventChip(droplet, $0) }
            if events.count > count {
                Button("\(events.count - count) more") { open(date) }.buttonStyle(.plain).font(.caption)
                    .foregroundStyle(.secondary).padding(.leading, Spacing.tiny)
            }
        }
        .padding(2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .opacity(Calendar.current.isDate(date, equalTo: day, toGranularity: .month) ? 1 : 0.45)
        .contentShape(.rect)
        .onTapGesture(count: 2) { if droplet.canWrite { droplet.write(EventDraft(on: date)) } }
        .overlay(alignment: .top) { Rectangle().fill(.primary.opacity(0.08)).frame(height: 1) }
        .overlay(alignment: .leading) { Rectangle().fill(.primary.opacity(0.08)).frame(width: 1) }
    }
}

// MARK: Agenda

private struct Agenda: View {
    let droplet: CalendarDroplet
    let events: [CalendarDroplet.Event]
    let days: [Date]
    let empty: String
    let detail: String

    static func days(of events: [CalendarDroplet.Event]) -> [Date] {
        Set(events.map { Calendar.current.startOfDay(for: $0.start) }).sorted()
    }

    var body: some View {
        if events.isEmpty {
            EmptyMessage(empty, detail: detail, symbol: "calendar")
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.medium) {
                    ForEach(days, id: \.self) { day in
                        let events = CalendarDroplet.events(events, on: day)
                        if !events.isEmpty {
                            VStack(alignment: .leading, spacing: Spacing.tiny) {
                                Text(day, format: .dateTime.weekday(.wide).day().month(.wide).year()).font(.detail)
                                    .foregroundStyle(Calendar.current.isDateInToday(day) ? .red : .secondary)
                                    .accessibilityAddTraits(.isHeader)
                                ForEach(events) { AgendaRow(droplet: droplet, event: $0) }
                            }
                        }
                    }
                }
                .padding(Spacing.medium)
            }
        }
    }
}

private struct AgendaRow: View {
    let droplet: CalendarDroplet
    let event: CalendarDroplet.Event
    @State private var isHovered = false
    @State private var isOpen = false

    var body: some View {
        HStack(spacing: Spacing.small) {
            Button {
                isOpen = true
            } label: {
                HStack(spacing: Spacing.small) {
                    Capsule().fill(event.color).frame(width: 4, height: 28)
                    Text(event.isAllDay ? "All day" : event.start.formatted(date: .omitted, time: .shortened))
                        .font(.detail).monospacedDigit().foregroundStyle(.secondary).frame(
                            width: 68, alignment: .leading)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(event.title).font(.control).lineLimit(1)
                        if let place = event.place, !place.isEmpty {
                            Text(place).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if let meeting = event.meeting, event.end > droplet.now { JoinButton(meeting: meeting) }
        }
        .padding(.horizontal, Spacing.small)
        .padding(.vertical, Spacing.tiny)
        .rowSurface(isSelected: false, isHovered: isHovered)
        .onHover { isHovered = $0 }
        .popover(isPresented: $isOpen) { EventDetails(droplet: droplet, event: event) }
    }
}
