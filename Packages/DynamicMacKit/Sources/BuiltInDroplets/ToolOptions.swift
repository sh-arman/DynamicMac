import SwiftUI

public struct TimerOptions: View {
    private let droplet: TimerDroplet

    public init(droplet: TimerDroplet) { self.droplet = droplet }

    public var body: some View {
        @Bindable var settings = droplet.settings
        ForEach(settings.minutes.indices, id: \.self) { index in
            Stepper(value: $settings.minutes[index], in: TimerPreferences.range) {
                Text("Button \(index + 1): \(settings.minutes[index]) minutes")
            }
        }
        Toggle("Play a sound when time is up", isOn: $settings.playsSound)
    }
}

public struct BatteryOptions: View {
    private let droplet: BatteryDroplet

    public init(droplet: BatteryDroplet) { self.droplet = droplet }

    public var body: some View {
        @Bindable var settings = droplet.settings
        Toggle("Say when the charger is connected or removed", isOn: $settings.announcesPower)
        Toggle("Warn at 20, 10 and 5 percent", isOn: $settings.warnsWhenLow)
    }
}
