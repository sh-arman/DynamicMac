import CoreKit
import Foundation

public typealias CaptureSettings = PreferenceStore<CapturePreferences>

public nonisolated struct CapturePreferences: Preferences {
    public var recognizesText = true
    /// The language of the text in images. `nil` finds it out by itself.
    public var language: String?
    /// A bookmark of the folder the user picked. `nil` turns screenshot history off.
    public var screenshotFolder: Data?

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case recognizesText = "captureRecognizesText"
        case language = "captureLanguage"
        case screenshotFolder = "captureScreenshotFolder"
    }
}
