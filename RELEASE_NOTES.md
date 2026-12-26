# DynamicMac 1.1.0

The first public release. DynamicMac turns the top of your screen into a small workspace, with or without a notch: what plays, your next meeting, a clipboard history with search, a file tray, notes, a calculator, a timer, a system monitor and more, all in one window and one island.

- **Island:** what plays, calendar, mail with the first words of messages from Apple Mail, a system card with a Clean button, and a layout that you arrange yourself.
- **Light:** measured on one MacBook Pro with M2 Pro, the open island with a made-up song needs about 1% of one core and 2% of the graphics chip. The effect on battery life was not measured. [All numbers](https://github.com/sh-arman/DynamicMac/blob/HEAD/docs/performance/PERFORMANCE_BEFORE_AFTER.md), also what did not get better.

## Install

Download the DMG below, or use Homebrew:

```sh
brew install --cask sh-arman/dynamicmac/dynamicmac
```

**macOS warns the first time you open it.** DynamicMac is free and is not notarized by Apple, which needs a paid developer account. Press Done, then Open Anyway in System Settings, Privacy & Security. [The guide](https://github.com/sh-arman/DynamicMac/blob/HEAD/docs/INSTALL.md) shows each step. The checksum is in the `.sha256` file.

## Works with

macOS 14 or later, on Apple silicon and Intel. Used by hand on macOS 27.3 with an M2 Pro. macOS 14 and Intel are untested.

## Good to know

- Controls for YouTube need a setting in the browser. The Permissions page shows where.
- Google has not verified the Gmail sign-in. It shows a warning and works for a limited number of people. Apple Mail and Apple Calendar work without it.
- Outlook works through the accounts of macOS.
- Updates are not automatic. Download the new version, or use `brew upgrade`.

All changes are in the [changelog](https://github.com/sh-arman/DynamicMac/blob/HEAD/CHANGELOG.md), all limits in [LIMITS.md](https://github.com/sh-arman/DynamicMac/blob/HEAD/docs/LIMITS.md).
