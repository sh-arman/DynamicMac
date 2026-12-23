import AppKit
import DesignSystem
import DropletKit
@preconcurrency import EventKit
import Observation
import SwiftUI

@Observable
public final class CalendarDroplet: Droplet {
    public let info = DropletInfo(
        id: "calendar", name: "Calendar", symbol: "calendar", summary: "Your next events today and tomorrow.",
        placement: .widget)

    struct Event: Identifiable, Equatable {
        let id: String
        let title: String
        let start: Date
        let color: Color
        let meeting: URL?
    }

    enum Access { case unknown, denied, granted }

    private(set) var access = Access.unknown
    private(set) var events: [Event] = []
    @ObservationIgnored private var store: EKEventStore?
    @ObservationIgnored private var observer: (any NSObjectProtocol)?

    public init() {}

    public func start() {
        readAccess()
        guard access == .granted, observer == nil else { return }
        let store = EKEventStore()
        self.store = store
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) {
            [weak self] _ in MainActor.assumeIsolated { self?.load() }
        }
        load()
    }

    public func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        store = nil
        events = []
    }

    public func makeView() -> AnyView { AnyView(CalendarWidget(info: info, droplet: self)) }

    func requestAccess() async {
        _ = try? await EKEventStore().requestFullAccessToEvents()
        start()
    }

    func load() {
        guard let store,
            let end = Calendar.current.date(byAdding: .day, value: 2, to: Calendar.current.startOfDay(for: .now))
        else { return }
        let found = store.events(matching: store.predicateForEvents(withStart: .now, end: end, calendars: nil))
        events = found.filter { !$0.isAllDay && $0.status != .canceled }.prefix(3).map { event in
            Event(
                id: "\(event.eventIdentifier ?? "")\(event.startDate.timeIntervalSince1970)",
                title: event.title ?? "Untitled",
                start: event.startDate, color: Color(cgColor: event.calendar.cgColor),
                meeting: event.url.flatMap { $0.scheme == "https" ? $0 : nil })
        }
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

private struct CalendarWidget: View {
    let info: DropletInfo
    let droplet: CalendarDroplet

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            WidgetHeader(info: info)
            switch droplet.access {
            case .unknown:
                Text("See your next events here.").font(.caption).foregroundStyle(.secondary)
                Button("Allow Calendar") { Task { await droplet.requestAccess() } }.controlSize(.small)
            case .denied:
                Text("Calendar access is off.").font(.caption).foregroundStyle(.secondary)
                Button("Open Settings") {
                    if let url = URL(
                        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")
                    {
                        NSWorkspace.shared.open(url)
                    }
                }
                .controlSize(.small)
            case .granted:
                if droplet.events.isEmpty {
                    Text("Nothing until the day after tomorrow").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(droplet.events) { event in
                    HStack(spacing: 6) {
                        Capsule().fill(event.color).frame(width: 3, height: 14)
                        Text(event.start, format: .dateTime.hour().minute())
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        Text(event.title).lineLimit(1)
                        Spacer(minLength: 0)
                        if let meeting = event.meeting {
                            Button("Join") { NSWorkspace.shared.open(meeting) }
                                .buttonStyle(.borderless)
                        }
                    }
                    .font(.caption)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        // Started events drop out as time passes.
        .task {
            while !Task.isCancelled {
                droplet.load()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }
}
