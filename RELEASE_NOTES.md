# DynamicMac 1.1.0

A new layout with more room for mail, and much less work for the graphics chip while something plays.

## New

- Mail shows who wrote, the subject, the first words of messages from Apple Mail, and which account they belong to. You can turn the first words off in the Mail settings. They are not saved.
- The calendar shows your next event when today is free, and has a way back to today.
- The Overview layout: calendar, mail and system. Choose it under Settings, Dynamic Island, Layout.
- The system card is lower when it is wide, and the pages fit a small window.

## Faster

Measured on one MacBook Pro with M2 Pro, with the island open and a made-up song: about 2% of the graphics chip instead of 14%, and about 11% less energy used by the app. The effect on battery life was not measured. [All numbers](https://github.com/sh-arman/DynamicMac/blob/HEAD/docs/performance/PERFORMANCE_BEFORE_AFTER.md), also what did not get better.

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
