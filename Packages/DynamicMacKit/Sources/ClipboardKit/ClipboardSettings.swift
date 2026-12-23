import CoreKit
import Foundation
import PersistenceKit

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
    /// Zero is no limit.
    public var maxHistoryMegabytes = 0
    public var maxItemMegabytes = 50
    /// Kinds that are not saved on their own. Saving by hand still works.
    public var skippedKinds: Set<ClipKind> = []
    /// Open the history with the last search instead of an empty one.
    public var keepsSearch = false
    public var ignoredApps = Set(Self.defaultIgnoredApps.keys)
    var pausedUntil: Date?

    public init() {}

    /// The defaults, without anything that would delete clips or save more than the user agreed to.
    public var restored: Self {
        var result = Self()
        result.isEnabled = isEnabled
        result.pausedUntil = pausedUntil
        result.ignoredApps = ignoredApps
        result.skippedKinds = skippedKinds
        result.retentionDays = retentionDays
        result.maxHistoryMegabytes = maxHistoryMegabytes
        return result
    }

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
        case maxHistoryMegabytes = "clipboardMaxHistoryMegabytes"
        case maxItemMegabytes = "clipboardMaxItemMegabytes"
        case skippedKinds = "clipboardSkippedKinds"
        case keepsSearch = "clipboardKeepsSearch"
        case ignoredApps = "clipboardIgnoredApps"
        case pausedUntil = "clipboardPausedUntil"
    }
}
