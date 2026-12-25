# DynamicMac 1.0.0

The first public release. DynamicMac turns the top of your screen into a small workspace, with or without a notch: what plays, your next meeting, a clipboard history with search, a file tray, notes, a calculator, a timer, a system monitor and more, all in one window and one island.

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
- While a song or video plays, the open island redraws more than it should and uses more of the graphics chip. The next update works on this.
- Updates are not automatic. Download the new version, or use `brew upgrade`.

All changes are in the [changelog](https://github.com/sh-arman/DynamicMac/blob/HEAD/CHANGELOG.md), all limits in [LIMITS.md](https://github.com/sh-arman/DynamicMac/blob/HEAD/docs/LIMITS.md).
