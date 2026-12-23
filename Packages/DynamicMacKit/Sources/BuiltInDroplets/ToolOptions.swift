import SwiftUI

public struct TimerOptions: View {
    private let droplet: TimerDroplet

    public init(droplet: TimerDroplet) { self.droplet = droplet }

    public var body: some View {
        @Bindable var settings = droplet.settings
        Section("Buttons on the card") {
            ForEach(settings.minutes.indices, id: \.self) { index in
                Stepper(value: $settings.minutes[index], in: TimerPreferences.range) {
                    Text("Button \(index + 1): \(settings.minutes[index]) minutes")
                }
            }
            Toggle("Play a sound when time is up", isOn: $settings.playsSound)
        }
        Section("Focus timer") {
            Stepper("Focus for \(settings.focusMinutes) minutes", value: $settings.focusMinutes, in: 5...120, step: 5)
            Stepper("Break for \(settings.breakMinutes) minutes", value: $settings.breakMinutes, in: 1...30)
            Stepper(
                "Last break for \(settings.longBreakMinutes) minutes", value: $settings.longBreakMinutes, in: 5...60,
                step: 5)
            Stepper("Focus \(settings.rounds) times in a row", value: $settings.rounds, in: 1...8)
            Toggle("Start the next focus or break by itself", isOn: $settings.startsNext)
        }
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

public struct SystemOptions: View {
    private let droplet: SystemDroplet

    public init(droplet: SystemDroplet) { self.droplet = droplet }

    public var body: some View {
        @Bindable var settings = droplet.settings
        Section {
            Picker("Look every", selection: $settings.interval) {
                ForEach(SystemPreferences.intervals, id: \.self) { seconds in
                    Text(seconds == 1 ? "Second" : "\(seconds) seconds").tag(seconds)
                }
            }
            Picker("Graph on the card", selection: $settings.graph) { values }
            Picker("Beside the notch", selection: $settings.besideNotch) {
                Text("Nothing").tag(SystemPreferences.Value?.none)
                ForEach(SystemPreferences.Value.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
            }
        } footer: {
            Text("Looking more often uses more of the processor and battery.")
        }
        Section("Warn when") {
            Toggle("The Mac is hot and slows down", isOn: $settings.warnsAboutHeat)
            Toggle("Memory is running out", isOn: $settings.warnsAboutMemory)
            Toggle("The processor has been over 90% for a minute", isOn: $settings.warnsAboutProcessor)
            Toggle("The disk is almost full", isOn: $settings.warnsAboutSpace)
            if settings.warnsAboutSpace {
                Picker("Less free space than", selection: $settings.leastSpace) {
                    ForEach(SystemPreferences.spaces, id: \.self) { Text("\($0) GB").tag($0) }
                }
            }
        }
    }

    private var values: some View {
        ForEach(SystemPreferences.Value.allCases, id: \.self) { Text($0.title).tag($0) }
    }
}
