import DesignSystem
import SwiftUI

/// An event in the color of its calendar. A click shows the rest.
struct EventChip: View {
    private let droplet: CalendarDroplet
    private let event: CalendarDroplet.Event
    /// The height that its time takes. Without it the event is one line.
    private let height: CGFloat?
    @State private var isOpen = false

    init(_ droplet: CalendarDroplet, _ event: CalendarDroplet.Event, height: CGFloat? = nil) {
        self.droplet = droplet
        self.event = event
        self.height = height
    }

    var body: some View {
        Button {
            isOpen = true
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(event.title).font(.caption.weight(.medium)).lineLimit(height.map { $0 > 60 ? 2 : 1 } ?? 1)
                if let height, height > 34 {
                    Text(event.start, format: .dateTime.hour().minute()).font(.caption2).foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.leading, 6)
            .padding(.vertical, 1)
            .frame(maxWidth: .infinity, minHeight: 16, maxHeight: height ?? 17, alignment: .topLeading)
            .background(event.color.opacity(isOpen ? 0.45 : 0.25))
            .overlay(alignment: .leading) { Rectangle().fill(event.color).frame(width: 3) }
            .clipShape(.rect(cornerRadius: 4))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .opacity(event.end < droplet.now ? 0.6 : 1)
        .popover(isPresented: $isOpen) { EventDetails(droplet: droplet, event: event) }
        .accessibilityLabel(
            event.isAllDay ? event.title : "\(event.title), \(event.start.formatted(date: .omitted, time: .shortened))")
    }
}

struct EventDetails: View {
    let droplet: CalendarDroplet
    let event: CalendarDroplet.Event
    @Environment(\.dismiss) private var dismiss
    @State private var isDeleting = false
    @State private var more = CalendarDroplet.Details()
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                Circle().fill(event.color).frame(width: 10, height: 10)
                Text(event.title).font(.headline).textSelection(.enabled)
            }
            Text(time).font(.callout)
            if let place = event.place, !place.isEmpty { Label(place, systemImage: "mappin.and.ellipse") }
            if let calendar = event.calendar { Label(calendar, systemImage: "calendar") }
            if more.repeats != .never { Label("Repeats: \(more.repeats.rawValue.lowercased())", systemImage: "repeat") }
            if more.alarm != .none {
                Label("Reminder: \(more.alarm.text(isAllDay: event.isAllDay).lowercased())", systemImage: "bell")
            }
            if let zone = more.zone,
                zone.secondsFromGMT(for: event.start) != TimeZone.current.secondsFromGMT(for: event.start)
            {
                Label("\(clock(in: zone)) in \(zone.label)", systemImage: "globe")
            }
            if !more.guests.isEmpty {
                Label {
                    Text(more.guests.prefix(8).joined(separator: "\n"))
                    if more.guests.count > 8 { Text("and \(more.guests.count - 8) more") }
                } icon: {
                    Image(systemName: "person.2")
                }
            }
            if let notes = event.notes, !notes.isEmpty {
                ScrollView { Text(notes).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                    .frame(maxHeight: 120)
            }
            if let problem { Text(problem).foregroundStyle(.orange) }
            HStack {
                if let meeting = event.meeting { JoinButton(meeting: meeting) }
                Spacer()
                if event.isEditable {
                    Button("Delete…", role: .destructive) { isDeleting = true }
                    Button("Edit…") {
                        dismiss()
                        droplet.write(EventDraft(event))
                    }
                } else if event.reference != nil {
                    Button("Open Calendar") { Automation.launch("com.apple.iCal") }
                        .help("Events with guests and events in fixed calendars are changed in the Calendar app")
                }
            }
            .quietButton()
        }
        .font(.callout)
        .padding(Spacing.large)
        .frame(width: 320)
        .onAppear { more = droplet.details(of: event) }
        .confirmationDialog("Delete “\(event.title)”?", isPresented: $isDeleting) {
            Button(event.isRepeating ? "Delete Only This Event" : "Delete Event", role: .destructive) { delete(false) }
            if event.isRepeating {
                Button("Delete This and Later Events", role: .destructive) { delete(true) }
            }
        } message: {
            Text("It is deleted from your calendar on this Mac, and on every device that shares the calendar.")
        }
    }

    private func clock(in zone: TimeZone) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = zone
        return event.start.formatted(style)
    }

    private var time: String {
        let last = event.isAllDay ? event.end.addingTimeInterval(-1) : event.end
        if event.isAllDay {
            let start = event.start.formatted(date: .long, time: .omitted)
            return Calendar.current.isDate(event.start, inSameDayAs: last)
                ? "\(start), all day" : "\(start) to \(last.formatted(date: .long, time: .omitted))"
        }
        let isOneDay = Calendar.current.isDate(event.start, inSameDayAs: last)
        return
            "\(event.start.formatted(date: .long, time: .shortened)) to \(last.formatted(date: isOneDay ? .omitted : .long, time: .shortened))"
    }

    private func delete(_ laterToo: Bool) {
        do {
            try droplet.delete(event, laterToo: laterToo)
            dismiss()
        } catch {
            problem = error.text
        }
    }
}

struct EventEditor: View {
    let droplet: CalendarDroplet
    @State var draft: EventDraft
    @State private var before = EventDraft(from: .now)
    @State private var zones: [TimeZone] = []
    @State private var isAsking = false
    @State private var problem: String?
    @FocusState private var isNaming: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                TextField("Title", text: $draft.title).focused($isNaming)
                TextField("Place or meeting link", text: $draft.place)
                Toggle("All day", isOn: $draft.isAllDay)
                DatePicker(
                    "Starts",
                    selection: Binding {
                        draft.start
                    } set: {
                        draft.move(to: $0)
                    }, displayedComponents: parts
                )
                .environment(\.timeZone, draft.isAllDay ? .current : draft.zone)
                DatePicker("Ends", selection: $draft.end, in: draft.start..., displayedComponents: parts)
                    .environment(\.timeZone, draft.isAllDay ? .current : draft.zone)
                if !draft.isAllDay {
                    Picker(
                        "Time zone",
                        selection: Binding {
                            draft.zone
                        } set: {
                            draft.change(to: $0)
                        }
                    ) {
                        ForEach(zones, id: \.self) { Text($0.label).tag($0) }
                    }
                }
                Picker("Repeats", selection: $draft.repeats) {
                    ForEach(EventRepeat.allCases.filter { $0 != .custom || draft.repeats == .custom }) {
                        Text($0.rawValue).tag($0)
                    }
                }
                if ![.never, .custom].contains(draft.repeats) {
                    Toggle(
                        "Ends on a day",
                        isOn: Binding {
                            draft.lastDay != nil
                        } set: {
                            draft.lastDay =
                                $0 ? Calendar.current.date(byAdding: .month, value: 3, to: draft.start) : nil
                        })
                    if let lastDay = draft.lastDay {
                        DatePicker(
                            "Last day",
                            selection: Binding {
                                max(lastDay, draft.start)
                            } set: {
                                draft.lastDay = $0
                            }, in: draft.start..., displayedComponents: .date)
                    }
                }
                Picker("Reminder", selection: $draft.alarm) {
                    let choices = EventAlarm.choices(isAllDay: draft.isAllDay)
                    ForEach(choices + (choices.contains(draft.alarm) ? [] : [draft.alarm]), id: \.self) {
                        Text($0.text(isAllDay: draft.isAllDay)).tag($0)
                    }
                }
                Picker("Calendar", selection: $draft.calendarID) {
                    ForEach(droplet.writableCalendars, id: \.calendarIdentifier) {
                        Text($0.title).tag($0.calendarIdentifier)
                    }
                }
                TextField("Notes", text: $draft.notes, axis: .vertical).lineLimit(3...6)
            }
            .formStyle(.grouped)
            HStack {
                if let problem { Text(problem).font(.callout).foregroundStyle(.orange) }
                Spacer()
                Button("Cancel") { droplet.draft = nil }.keyboardShortcut(.cancelAction)
                Button(draft.original == nil ? "Add Event" : "Save") {
                    // A rule belongs to all later events, so a new one leaves nothing to ask.
                    if draft.original?.isRepeating != true {
                        save(false)
                    } else if draft.repeats != before.repeats || draft.lastDay != before.lastDay {
                        save(true)
                    } else {
                        isAsking = true
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!draft.isComplete)
            }
            .padding([.horizontal, .bottom], Spacing.large)
        }
        .frame(width: 460, height: 560)
        .onAppear {
            isNaming = true
            before = draft
            let known = TimeZone.knownTimeZoneIdentifiers.compactMap(TimeZone.init(identifier:))
            zones = known.contains(draft.zone) ? known : [draft.zone] + known
        }
        .confirmationDialog("This event repeats. What do you want to change?", isPresented: $isAsking) {
            Button("Only This Event") { save(false) }
            Button("This and Later Events") { save(true) }
        }
    }

    private var parts: DatePickerComponents { draft.isAllDay ? .date : [.date, .hourAndMinute] }

    private func save(_ laterToo: Bool) {
        do {
            try droplet.save(draft, laterToo: laterToo)
            droplet.draft = nil
        } catch {
            problem = error.text
        }
    }
}
