import DesignSystem
import DropletKit
import Foundation
import Observation
import SwiftUI

@Observable
public final class AwakeDroplet: Droplet {
    public let info = DropletInfo(
        id: "awake", name: "Stay Awake", symbol: "cup.and.saucer.fill", summary: "Keeps the display on for a while.",
        placement: .widget, isShort: true)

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
        HStack(spacing: Spacing.small) {
            Image(systemName: info.symbol)
                .foregroundStyle(droplet.until == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(info.name).font(.callout.weight(.medium)).lineLimit(1)
                if let until = droplet.until {
                    Text(until == .distantFuture ? "On" : "Until \(until.formatted(date: .omitted, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            if droplet.until != nil {
                Button("Turn Off") { droplet.turnOff() }.quietButton()
            } else {
                Menu("Turn On") {
                    Button("For 30 Minutes") { droplet.turnOn(for: 1800) }
                    Button("For 2 Hours") { droplet.turnOn(for: 7200) }
                    Button("Until I Turn It Off") { droplet.turnOn(for: nil) }
                }
                .menuStyle(.button)
                .quietButton()
                .menuIndicator(.hidden)
                .fixedSize()
            }
        }
        .frame(maxHeight: .infinity)
    }
}
