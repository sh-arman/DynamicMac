import Foundation
import Observation

@Observable
public final class CaptureSettings {
    public var recognizesText: Bool { didSet { defaults.set(recognizesText, forKey: "captureRecognizesText") } }
    /// A bookmark of the folder the user picked. `nil` turns screenshot history off.
    public var screenshotFolder: Data? { didSet { defaults.set(screenshotFolder, forKey: "captureScreenshotFolder") } }

    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        recognizesText = defaults.object(forKey: "captureRecognizesText") as? Bool ?? true
        screenshotFolder = defaults.data(forKey: "captureScreenshotFolder")
    }
}
