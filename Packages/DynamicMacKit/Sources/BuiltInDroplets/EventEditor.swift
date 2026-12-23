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
        .confirmationDialog("Delete “\(event.title)”?", isPresented: $isDeleting) {
            Button(event.isRepeating ? "Delete Only This Event" : "Delete Event", role: .destructive) { delete(false) }
            if event.isRepeating {
                Button("Delete This and Later Events", role: .destructive) { delete(true) }
            }
        } message: {
            Text("It is deleted from your calendar on this Mac, and on every device that shares the calendar.")
        }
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
                    }, displayedComponents: parts)
                DatePicker("Ends", selection: $draft.end, in: draft.start..., displayedComponents: parts)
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
                    if draft.original?.isRepeating == true { isAsking = true } else { save(false) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!draft.isComplete)
            }
            .padding([.horizontal, .bottom], Spacing.large)
        }
        .frame(width: 440, height: 430)
        .onAppear { isNaming = true }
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
