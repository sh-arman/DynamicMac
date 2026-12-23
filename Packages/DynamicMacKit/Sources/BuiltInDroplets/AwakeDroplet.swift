import DesignSystem
import DropletKit
import Foundation
import Observation
import SwiftUI

@Observable
public final class AwakeDroplet: Droplet {
    public let info = DropletInfo(
        id: "awake", name: "Stay Awake", symbol: "cup.and.saucer.fill", summary: "A button that keeps the display on.",
        placement: .button)

    /// When it turns itself off. `.distantFuture` means the user does it.
    private(set) var until: Date?
    @ObservationIgnored private var activity: (any NSObjectProtocol)?
    @ObservationIgnored private var task: Task<Void, Never>?

    public init() {}

    public func start() {}
    public func stop() { turnOff() }
    public func makeView() -> AnyView { AnyView(AwakeButton(droplet: self)) }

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

private struct AwakeButton: View {
    let droplet: AwakeDroplet

    var body: some View {
        RoundButton(title, symbol: "cup.and.saucer.fill", isSelected: droplet.until != nil) {
            if droplet.until == nil { droplet.turnOn(for: nil) } else { droplet.turnOff() }
        }
        .contextMenu {
            Button("For 30 Minutes") { droplet.turnOn(for: 1800) }
            Button("For 2 Hours") { droplet.turnOn(for: 7200) }
            Button("Until I Turn It Off") { droplet.turnOn(for: nil) }
        }
    }

    private var title: String {
        guard let until = droplet.until else { return "Stay Awake" }
        return until == .distantFuture
            ? "Stay Awake is on" : "Awake until \(until.formatted(date: .omitted, time: .shortened))"
    }
}
