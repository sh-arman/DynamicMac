# DynamicMac

A native macOS app that turns the top of your screen into a small workspace. Everything stays on your Mac.

- **Island:** opens from the notch, or floats at the top of a display without one.
- **Clipboard history:** search text, links, images, files, code and colors. Pin, favorite and sort clips into categories. Choose which kinds are saved, for how long and how much.
- **Text in images:** screenshots and pictures become searchable. Copy text from anything on screen.
- **File tray:** drop files on the island and drag them out later. Your files are never moved.
- **Now playing:** Music, Spotify, and YouTube and YouTube Music in Safari and Chrome, with play, skip and seek.
- **Calendar and mail:** your next events with a Join button and reminders, and unread mail, from the calendars and the Mail app of this Mac or straight from Gmail.
- **One window:** every feature and all settings are in it. The whole calendar by day, week, month or as a list, where you can add, change and delete events of this Mac. Notes with folders, tags, search and Markdown. A calculator that reads whole formulas. A system monitor.
- **Command search:** finds every page, action and note from the keyboard, and works out formulas.
- **Notifications:** new mail, meetings, downloads, timers and warnings, each open, beside the notch or off, with quiet hours.
- **Focus timer and downloads:** focus and breaks in turn, and the progress of files on their way to a folder you pick.
- **Cleaner:** app caches, old logs, old downloads and large files, only in folders you allow. You see every file first, and what you confirm goes to the Trash. Clean on the system card moves app caches and old logs there with one press.
- **Your layout:** drag features in, out and around the island, and add the apps you use most.
- **Your look:** light, dark or Custom: glass, colors, cards, edges, shadows, corners and motion, with a live preview.

**Works with** macOS 14 or later, with and without a notch. Built for Apple silicon and Intel. Tried by hand on one Mac so far, a MacBook Pro with M2 Pro and macOS 27.3. Starting the app was checked on macOS 15 and 26. macOS 14 and Intel are untested.

## Install

Get the DMG from the [releases page](https://github.com/sh-arman/DynamicMac/releases) and drag DynamicMac to Applications. The app is not notarized by Apple, so macOS warns the first time. [INSTALL.md](docs/INSTALL.md) shows the way past it, how to check, update and remove the app, and what to do about common problems.

## Shortcuts

| Keys | Action |
| --- | --- |
| ⌃⌥K | Command search |
| ⇧⌘V | Clipboard history |
| ⌃⌥I | Open the island |
| ⌃⌥T | Copy text from the screen |

Change them in Settings. If you hide the menu bar icon, open DynamicMac again from Applications to get to its main window and settings.

## Privacy

- The app goes online for two things: your mail and calendar at Google, after you sign in to Gmail, and the pictures of YouTube videos, which you can turn off. `OnlineClient` and `VideoPicture` hold every request.
- Nothing is saved until you agree on the first screen.
- Copies that an app marks as private are never read. Text that looks like a key or a card number is skipped.
- An ordinary password copied as plain text looks like any other text and can be saved. Pause the history when you need to, or add the app to the ignored list.
- The history is not encrypted by the app. FileVault protects it when the Mac is off.

| Permission | Asked when | Used for |
| --- | --- | --- |
| Accessibility | You turn on pasting right away | Pressing ⌘V for you |
| Screen Recording | You take a screenshot or copy text from the screen | Reading the area you select, once |
| Calendar | You connect Calendar | Showing your events and meeting links, and adding, changing or deleting an event when you press Save or confirm Delete |
| Automation | You connect Now Playing or Mail, for each app | Controlling Music, Spotify and YouTube pages, and reading the sender, subject and date of new mail |

The app moves files only in the cleaner, to the Trash, in folders you allowed: after you saw the list and confirmed, or, for app caches and old logs, when you press Clean on the system card.

All of them are optional. Settings, Privacy shows which ones are allowed. The full [privacy policy](Packages/DynamicMacKit/Sources/AppShell/Resources/PrivacyPolicy.md) is in the app too.

## Accounts and browsers

- **Google, Outlook and Exchange:** add the account in System Settings, under Internet Accounts, and turn on Mail and Calendars. macOS signs in and syncs. DynamicMac never sees a password.
- **The Outlook app:** the new Outlook has no way for other apps to read it, so add its account to macOS, and its mail appears through the Mail app.
- **YouTube:** the title and the picture of the video show right away. The picture comes from YouTube, which you can turn off. For pause, skip and the time, turn on Allow JavaScript from Apple Events once in the browser. Settings, Permissions shows where. DynamicMac reads the addresses of your tabs to find YouTube and looks inside no other page.

## Build

You need Xcode 27. The app runs on macOS 14 or later.

```sh
git clone https://github.com/sh-arman/DynamicMac.git
open DynamicMac/DynamicMac.xcodeproj
```

Press Run. No developer account is needed. The app appears in the menu bar and in the Dock. Each can be turned off in Settings, General.

macOS may forget granted permissions after each ad-hoc signed build. To avoid that, copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and enter your team ID. Git ignores that file.

To test, run `swift test --package-path Packages/DynamicMacKit`. The app is written in Swift 6 with SwiftUI inside AppKit windows. [ARCHITECTURE.md](ARCHITECTURE.md) explains the modules. The only dependency is [GRDB](https://github.com/groue/GRDB.swift), for the database.

## Known limits

- Without a setting in the browser, YouTube shows only the title and the picture.
- Gmail sign-in is not verified by Google. It shows a warning, and only a limited number of people can use it.
- Outlook has no sign-in of its own. Add the account to macOS and use it through Apple Mail and Calendar.
- There is no graphics load and no temperature in the system monitor, because macOS has no public way to read them.

The full list, with the reasons, is in [LIMITS.md](docs/LIMITS.md).

## More

[Changes](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Tests](TESTING.md) · [Measurements](docs/performance)

Made by [Shajedul Hasan Arman](https://github.com/sh-arman). [MIT license](LICENSE).
