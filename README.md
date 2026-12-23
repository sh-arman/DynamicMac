# DynamicMac

A native macOS app that turns the top of your screen into a small workspace. Everything stays on your Mac.

- **Island:** opens from the notch, or floats at the top of a display without one.
- **Clipboard history:** search text, links, images, files, code and colors. Pin, favorite and sort clips into categories.
- **Text in images:** screenshots and pictures become searchable. Copy text from anything on screen.
- **File tray:** drop files on the island and drag them out later. Your files are never moved.
- **Droplets:** timer, battery, calendar, stay awake, and controls for Music and Spotify.

**Status:** version 0.1, for testing. Automated tests run on macOS 27. See [TESTING.md](TESTING.md) for what still needs a person and a real Mac.

## Shortcuts

| Keys | Action |
| --- | --- |
| ⇧⌘V | Clipboard history |
| ⌃⌥I | Open the island |
| ⌃⌥T | Copy text from the screen |

Change them in Settings.

## Privacy

- The app has no network access. macOS enforces this through the App Sandbox.
- Nothing is saved until you agree on the first screen.
- Copies that an app marks as private are never read. Text that looks like a key or a card number is skipped.
- An ordinary password copied as plain text looks like any other text and can be saved. Pause the history when you need to, or add the app to the ignored list.
- The history is not encrypted by the app. FileVault protects it when the Mac is off.

| Permission | Asked when | Used for |
| --- | --- | --- |
| Accessibility | You turn on pasting right away | Pressing ⌘V for you |
| Screen Recording | You copy text from the screen | Reading the area you select, once |
| Calendar | You allow it in the Calendar Droplet | Showing your next events |
| Automation | You turn on Now Playing | Controlling Music and Spotify |

All of them are optional.

## Build

You need Xcode 27. The app runs on macOS 14 or later.

```sh
git clone https://github.com/sh-arman/DynamicMac.git
open DynamicMac/DynamicMac.xcodeproj
```

Press Run. No developer account is needed. The app appears in the menu bar, not the Dock.

macOS may forget granted permissions after each ad-hoc signed build. To avoid that, copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and enter your team ID. Git ignores that file.

## Contributing

Read [ARCHITECTURE.md](ARCHITECTURE.md) and [TESTING.md](TESTING.md) first. Never commit real clipboard content or personal screenshots.

[MIT license](LICENSE)
