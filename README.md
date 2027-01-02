<img src="App/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="112" alt="The DynamicMac icon">

# DynamicMac

A native macOS app that turns the top of your screen into a small workspace. Everything stays on your Mac.

[![Version](https://img.shields.io/github/v/release/sh-arman/DynamicMac?label=version)](https://github.com/sh-arman/DynamicMac/releases/latest)
[![Downloads](https://img.shields.io/endpoint?url=https%3A%2F%2Fsh-arman.github.io%2FDynamicMac%2Fdownloads.json)](https://github.com/sh-arman/DynamicMac/releases)

![The open island with calendar, mail and system](docs/images/island.webp)

## Download

**[Download DynamicMac for macOS](https://github.com/sh-arman/DynamicMac/releases/latest/download/DynamicMac.dmg)** (7.5 MB, free, macOS 14 or later)

Open the file and drag DynamicMac to Applications. Or use [Homebrew](https://brew.sh), and press y when it asks whether to trust this app:

```sh
brew install --cask sh-arman/dynamicmac/dynamicmac
```

### Open it the first time

<img src="docs/images/first-open.webp" width="200" align="right" alt="The warning of macOS: DynamicMac.app Not Opened, with the buttons Move to Trash and Done">

macOS shows "DynamicMac.app Not Opened" and says that Apple could not verify it. This does not mean that malware was found. DynamicMac is free and open source, and Apple checks only apps from paid developer accounts.

1. Open DynamicMac. In the warning, press **Done**. Do not press **Move to Trash**, because that removes the app.
2. Open **System Settings > Privacy & Security** and scroll down to **Security**.
3. Next to DynamicMac, press **Open Anyway** and confirm with your Mac password or Touch ID.

You do this once. After an update from a new DMG, macOS may ask again. If you don't see Open Anyway, open the app again and go back to that page.

[The install guide](docs/INSTALL.md) has more: checking the file, updating, removing, and common problems.

## What it does

![The dashboard of the window](docs/images/dashboard.webp)

| Clipboard in the island | The window |
| --- | --- |
| ![Clips in the island](docs/images/clipboard.webp) | ![The clipboard page of the window](docs/images/window.webp) |

- **Island:** opens from the notch, or floats at the top of a display without one.
- **Clipboard history:** search text, links, images, files, code and colors. Pin, favorite and sort clips into categories. Choose which kinds are saved, for how long and how much.
- **Text in images:** screenshots and pictures become searchable. Copy text from anything on screen.
- **File tray:** drop files on the island and drag them out later. Your files are never moved.
- **Now playing:** Music, Spotify, and YouTube and YouTube Music in Safari and Chrome, with play, skip and seek.
- **Calendar and mail:** your next events with a Join button and reminders, and your mail, read and unread, from the calendars and the Mail app of this Mac or straight from Gmail.
- **One window:** every feature and all settings are in it. The whole calendar by day, week, month or as a list, where you can add, change and delete events of this Mac. Notes with folders, tags, search and Markdown. A calculator that reads whole formulas. A system monitor.
- **Command search:** finds every page, action and note from the keyboard, and works out formulas.
- **Notifications:** new mail, meetings, downloads, timers and warnings, each open, beside the notch or off, with quiet hours.
- **Focus timer and downloads:** focus and breaks in turn, and the progress of files on their way to a folder you pick.
- **Cleaner:** app caches, old logs, old downloads and large files, only in folders you allow. You see every file first, and what you confirm goes to the Trash. Clean on the system card moves app caches and old logs there with one press.
- **Your layout:** drag features in, out and around the island, and add the apps you use most.
- **Your look:** light, dark or Custom: glass, colors, cards, edges, shadows, corners and motion, with a live preview.

**Works with** macOS 14 or later, with and without a notch. Built for Apple silicon and Intel. Tried by hand on one Mac so far, a MacBook Pro with M2 Pro and macOS 27.3. Starting the app was checked on macOS 15 and 26. macOS 14 and Intel are untested.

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
| Automation | You connect Now Playing or Mail, for each app | Controlling Music, Spotify and YouTube pages, and reading the sender, subject, date and first words of mail |

The app moves files only in the cleaner, to the Trash, in folders you allowed: after you saw the list and confirmed, or, for app caches and old logs, when you press Clean on the system card.

All of them are optional, and nothing connects by itself. Settings, Privacy & Accounts lists what is connected, each with a Disconnect button. Settings, Advanced has a complete reset and the uninstall. The full [privacy policy](Packages/DynamicMacKit/Sources/AppShell/Resources/PrivacyPolicy.md) is in the app too.

## Accounts and browsers

- **Google, Outlook and Exchange:** add the account in System Settings, under Internet Accounts, and turn on Mail and Calendars. macOS signs in and syncs. DynamicMac never sees a password.
- **The Outlook app:** the new Outlook has no way for other apps to read it, so add its account to macOS, and its mail appears through the Mail app.
- **YouTube:** the title and the picture of the video show right away. The picture comes from YouTube, which you can turn off. For pause, skip and the time, turn on Allow JavaScript from Apple Events once in the browser. Settings, Permissions shows where. DynamicMac reads the addresses of your tabs to find YouTube and looks inside no other page.

## Known limits

- Without a setting in the browser, YouTube shows only the title and the picture.
- Gmail works best through your Mac: add the account to macOS and use Apple Mail and Calendar. The sign-in inside the app is not verified by Google, shows a warning and lets in only a limited number of people.
- Outlook has no sign-in of its own. Add the account to macOS and use it through Apple Mail and Calendar.
- There is no graphics load and no temperature in the system monitor, because macOS has no public way to read them.
- macOS draws a lot while the island opens and closes. This is not solved yet.

The full list, with the reasons, is in [LIMITS.md](docs/LIMITS.md).

## More

[Changes](CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Tests](TESTING.md) · [Measurements](docs/performance) · [Website](https://sh-arman.github.io/DynamicMac/)

## About me

I'm Shajedul Hasan Arman, a Computer Science PhD student at the University of Central Florida (UCF) and an AI and machine learning researcher. I made DynamicMac as an open-source project.

[Website](https://sh-arman.github.io/) · [Google Scholar](https://scholar.google.com/citations?user=HgD7uIAAAAAJ&hl=en) · [LinkedIn](https://www.linkedin.com/in/armanhasan98/) · [GitHub](https://github.com/sh-arman) · [Email](mailto:armanhassan504@gmail.com)

DynamicMac is free under the [MIT license](LICENSE).
