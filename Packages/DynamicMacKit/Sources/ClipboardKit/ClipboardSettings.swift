import CoreKit
import Foundation

public typealias ClipboardSettings = PreferenceStore<ClipboardPreferences>

public nonisolated struct ClipboardPreferences: Preferences {
    /// Off until the user agrees, because copies can contain anything.
    public var isEnabled = false
    public var skipsSecrets = true
    public var showsNotices = true
    /// Paste into the front app instead of only copying.
    public var pastesDirectly = false
    /// Days to keep clips. Zero keeps them until the user deletes them.
    public var retentionDays = 30
    public var maxItemMegabytes = 50
    public var ignoredApps = Set(Self.defaultIgnoredApps.keys)
    var pausedUntil: Date?

    public init() {}

    /// Password managers. Most also mark their copies as private; this is a second safeguard.
    public static let defaultIgnoredApps = [
        "com.apple.Passwords": "Passwords", "com.apple.keychainaccess": "Keychain Access",
        "com.1password.1password": "1Password", "com.agilebits.onepassword7": "1Password 7",
        "com.bitwarden.desktop": "Bitwarden", "org.keepassxc.keepassxc": "KeePassXC",
        "com.lastpass.LastPass": "LastPass",
        "com.dashlane.dashlanephonefinal": "Dashlane", "in.sinew.Enpass-Desktop": "Enpass",
    ]

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case isEnabled = "clipboardEnabled"
        case skipsSecrets = "clipboardSkipsSecrets"
        case showsNotices = "clipboardShowsNotices"
        case pastesDirectly = "clipboardPastesDirectly"
        case retentionDays = "clipboardRetentionDays"
        case maxItemMegabytes = "clipboardMaxItemMegabytes"
        case ignoredApps = "clipboardIgnoredApps"
        case pausedUntil = "clipboardPausedUntil"
    }
}
