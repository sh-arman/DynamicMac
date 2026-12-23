import DesignSystem
import DropletKit
import Foundation
import Observation
import SwiftUI

@Observable
public final class AwakeDroplet: Droplet {
    public let info = DropletInfo(
        id: "awake", name: "Stay Awake", symbol: "cup.and.saucer.fill", summary: "Keeps the display on for a while.",
        placement: .widget)

    /// When it turns itself off. `.distantFuture` means the user does it.
    private(set) var until: Date?
    @ObservationIgnored private var activity: (any NSObjectProtocol)?
    @ObservationIgnored private var task: Task<Void, Never>?

    public init() {}

    public func start() {}
    public func stop() { turnOff() }
    public func makeView() -> AnyView { AnyView(AwakeWidget(info: info, droplet: self)) }

    /// Pass `nil` to stay on until turned off. macOS also ends it when the app quits.
    func turnOn(for seconds: TimeInterval?) {
        turnOff()
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.idleDisplaySleepDisabled, .idleSystemSleepDisabled], reason: "Stay Awake is on in DynamicMac")
        until = seconds.map { Date.now.addingTimeInterval($0) } ?? .distantFuture
        guard let seconds else { return }
        task = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.turnOff() }
        }
    }

    func turnOff() {
        task?.cancel()
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        until = nil
    }
}

private struct AwakeWidget: View {
    let info: DropletInfo
    let droplet: AwakeDroplet

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            WidgetHeader(info: info)
            Spacer(minLength: 0)
            if let until = droplet.until {
                HStack {
                    Text(until == .distantFuture ? "On" : "Until \(until.formatted(date: .omitted, time: .shortened))")
                        .font(.title3.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Button("Turn Off") { droplet.turnOff() }.controlSize(.small)
                }
            } else {
                HStack(spacing: Spacing.snug) {
                    Button("30 min") { droplet.turnOn(for: 1800) }
                    Button("2 hr") { droplet.turnOn(for: 7200) }
                    Button("On") { droplet.turnOn(for: nil) }
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
            }
            Spacer(minLength: 0)
        }
    }
}
