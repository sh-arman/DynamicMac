# DynamicMac

A native macOS app that will combine a notch island, a visual clipboard history, a file tray and small modules called Droplets. Everything stays on your Mac.

**Status:** early development. Today the app has a menu bar item, a settings window and its local database. The island and clipboard are not built yet. See [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md).

## Requirements

- To run: macOS 14 or later
- To build: Xcode 27

## Build

```sh
git clone https://github.com/sh-arman/DynamicMac.git
open DynamicMac/DynamicMac.xcodeproj
```

Press Run. No developer account is needed. The app appears in the menu bar, not the Dock.

macOS may forget granted permissions after each ad-hoc signed build. To avoid that, copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and enter your team ID. Git ignores that file.

## Contributing

Read [ARCHITECTURE.md](ARCHITECTURE.md) and [TESTING.md](TESTING.md) first. Never commit real clipboard content or personal screenshots.

[MIT license](LICENSE)
