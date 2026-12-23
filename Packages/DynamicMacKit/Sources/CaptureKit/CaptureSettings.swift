import CoreKit
import Foundation

public typealias CaptureSettings = PreferenceStore<CapturePreferences>

public nonisolated struct CapturePreferences: Preferences {
    public var recognizesText = true
    /// A bookmark of the folder the user picked. `nil` turns screenshot history off.
    public var screenshotFolder: Data?

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case recognizesText = "captureRecognizesText"
        case screenshotFolder = "captureScreenshotFolder"
    }
}
