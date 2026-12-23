import Foundation
import Observation

@Observable
public final class ClipboardSettings {
    /// Off until the user agrees, because copies can contain anything.
    public var isEnabled: Bool { didSet { defaults.set(isEnabled, forKey: "clipboardEnabled") } }
    public var skipsSecrets: Bool { didSet { defaults.set(skipsSecrets, forKey: "clipboardSkipsSecrets") } }
    public var showsNotices: Bool { didSet { defaults.set(showsNotices, forKey: "clipboardShowsNotices") } }
    /// Paste into the front app instead of only copying.
    public var pastesDirectly: Bool { didSet { defaults.set(pastesDirectly, forKey: "clipboardPastesDirectly") } }
    /// Days to keep clips. Zero keeps them until the user deletes them.
    public var retentionDays: Int { didSet { defaults.set(retentionDays, forKey: "clipboardRetentionDays") } }
    public var maxItemMegabytes: Int { didSet { defaults.set(maxItemMegabytes, forKey: "clipboardMaxItemMegabytes") } }
    public var ignoredApps: Set<String> {
        didSet { defaults.set(ignoredApps.sorted(), forKey: "clipboardIgnoredApps") }
    }
    var pausedUntil: Date? { didSet { defaults.set(pausedUntil, forKey: "clipboardPausedUntil") } }

    @ObservationIgnored private let defaults: UserDefaults

    /// Password managers. Most also mark their copies as private; this is a second safeguard.
    public static let defaultIgnoredApps = [
        "com.apple.Passwords": "Passwords", "com.apple.keychainaccess": "Keychain Access",
        "com.1password.1password": "1Password", "com.agilebits.onepassword7": "1Password 7",
        "com.bitwarden.desktop": "Bitwarden", "org.keepassxc.keepassxc": "KeePassXC",
        "com.lastpass.LastPass": "LastPass",
        "com.dashlane.dashlanephonefinal": "Dashlane", "in.sinew.Enpass-Desktop": "Enpass",
    ]

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        isEnabled = defaults.bool(forKey: "clipboardEnabled")
        skipsSecrets = defaults.object(forKey: "clipboardSkipsSecrets") as? Bool ?? true
        showsNotices = defaults.object(forKey: "clipboardShowsNotices") as? Bool ?? true
        pastesDirectly = defaults.bool(forKey: "clipboardPastesDirectly")
        retentionDays = defaults.object(forKey: "clipboardRetentionDays") as? Int ?? 30
        maxItemMegabytes = defaults.object(forKey: "clipboardMaxItemMegabytes") as? Int ?? 50
        ignoredApps =
            (defaults.array(forKey: "clipboardIgnoredApps") as? [String]).map(Set.init)
            ?? Set(Self.defaultIgnoredApps.keys)
        pausedUntil = defaults.object(forKey: "clipboardPausedUntil") as? Date
    }
}
