# DynamicMac

A native macOS app that turns the top of your screen into a small workspace. Everything stays on your Mac.

- **Island:** opens from the notch, or floats at the top of a display without one.
- **Clipboard history:** search text, links, images, files, code and colors. Pin, favorite and sort clips into categories. Choose which kinds are saved, for how long and how much.
- **Text in images:** screenshots and pictures become searchable. Copy text from anything on screen.
- **File tray:** drop files on the island and drag them out later. Your files are never moved.
- **Now playing:** Music, Spotify, and YouTube and YouTube Music in Safari and Chrome, with play, skip and seek.
- **Calendar and mail:** your next events with a Join button and reminders, and unread mail, from the calendars and the Mail app of this Mac or straight from Gmail and Outlook.
- **One window:** every feature and all settings are in it. The whole calendar by day, week, month or as a list, where you can add, change and delete events of this Mac. Notes with folders, tags, search and Markdown. A calculator that reads whole formulas. A system monitor.
- **Command search:** finds every page, action and note from the keyboard, and works out formulas.
- **Notifications:** new mail, meetings, downloads, timers and warnings, each open, beside the notch or off, with quiet hours.
- **Focus timer and downloads:** focus and breaks in turn, and the progress of files on their way to a folder you pick.
- **Cleaner:** app caches, old logs, old downloads and large files, only in folders you allow. You see every file first, and what you confirm goes to the Trash.
- **Your layout:** drag features in, out and around the island, and add the apps you use most.
- **Your look:** light, dark or Custom: glass, colors, cards, edges, shadows, corners and motion, with a live preview.

**Status:** version 0.3, in development. Automated tests run on macOS 27. See [TESTING.md](TESTING.md) for what still needs a person and a real Mac.

## Shortcuts

| Keys | Action |
| --- | --- |
| ⌃⌥K | Command search |
| ⇧⌘V | Clipboard history |
| ⌃⌥I | Open the island |
| ⌃⌥T | Copy text from the screen |

Change them in Settings. If you hide the menu bar icon, open DynamicMac again from Applications to get to its main window and settings.

## Privacy

- The app goes online for one thing: the mail and calendar of Gmail and Outlook, after you sign in to them. `OnlineClient` holds every request and refuses any other server.
- Nothing is saved until you agree on the first screen.
- Copies that an app marks as private are never read. Text that looks like a key or a card number is skipped.
- An ordinary password copied as plain text looks like any other text and can be saved. Pause the history when you need to, or add the app to the ignored list.
- The history is not encrypted by the app. FileVault protects it when the Mac is off.

| Permission | Asked when | Used for |
| --- | --- | --- |
| Accessibility | You turn on pasting right away | Pressing ⌘V for you |
| Screen Recording | You copy text from the screen | Reading the area you select, once |
| Calendar | You connect Calendar | Showing your events and meeting links, and adding, changing or deleting an event when you press Save or confirm Delete |
| Automation | You connect Now Playing or Mail, for each app | Controlling Music, Spotify and YouTube pages, and reading the sender, subject and date of new mail |

The app moves files only in the cleaner, to the Trash, after you allowed the folder, saw the list and confirmed. To set up the Chrome extension you save one small file in Chrome's folder yourself, in a window of macOS.

All of them are optional. Settings, Privacy shows which ones are allowed. The full [privacy policy](Packages/DynamicMacKit/Sources/AppShell/Resources/PrivacyPolicy.md) is in the app too.

## Accounts and browsers

- **Google, Outlook and Exchange:** add the account in System Settings, under Internet Accounts, and turn on Mail and Calendars. macOS signs in and syncs. DynamicMac never sees a password.
- **The Outlook app:** the new Outlook has no way for other apps to read it, so its mail appears through the Mail app or after you sign in to Outlook here.
- **YouTube:** the title shows right away. For controls in Chrome, add the extension that comes with the app: Music and Video, Set Up Controls has the three steps. It runs on YouTube and YouTube Music only. In Safari, turn on Allow JavaScript from Apple Events in the Developer settings. DynamicMac reads the addresses of your tabs to find YouTube and looks inside no other page.

## Build

You need Xcode 27. The app runs on macOS 14 or later.

```sh
git clone https://github.com/sh-arman/DynamicMac.git
open DynamicMac/DynamicMac.xcodeproj
```

Press Run. No developer account is needed. The app appears in the menu bar and in the Dock. Each can be turned off in Settings, General.

macOS may forget granted permissions after each ad-hoc signed build. To avoid that, copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and enter your team ID. Git ignores that file.

## Contributing

Read [ARCHITECTURE.md](ARCHITECTURE.md) and [TESTING.md](TESTING.md) first. Never commit real clipboard content or personal screenshots.

[MIT license](LICENSE)
