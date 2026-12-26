# DynamicMac 1.1.1

Fixes for the bugs found in 1.1.0. Please update, because signing in to Gmail no longer works in 1.1.0.

- **Gmail:** signing in works again. You can also add the account to macOS and use it through Apple Mail and Calendar, without Google's warning.
- **YouTube and music:** what plays shows soon after it starts.
- **Clipboard:** copies show up sooner while you use the Mac, and a click on a clip shows "Copied" on it.
- **Window:** no more blue frame around Command Search when it opens.
- **Updates:** the password window of macOS no longer comes by surprise after an update. DynamicMac asks first whether to keep your Gmail sign-in or to sign in again.

## Install

Download the DMG below, or use Homebrew:

```sh
brew install --cask sh-arman/dynamicmac/dynamicmac
```

**macOS warns the first time you open it.** DynamicMac is free and is not notarized by Apple, which needs a paid developer account. Press Done (not the blue Move to Trash, which removes the app), then Open Anyway in System Settings, Privacy & Security. [The guide](https://github.com/sh-arman/DynamicMac/blob/HEAD/docs/INSTALL.md) shows each step. The checksum is in the `.sha256` file.

## Works with

macOS 14 or later, on Apple silicon and Intel. Used by hand on macOS 27.3 with an M2 Pro. macOS 14 and Intel are untested.

## Good to know

- Controls for YouTube need a setting in the browser. The Permissions page shows where.
- Google has not verified the Gmail sign-in inside the app. It shows a warning and works for a limited number of people. To avoid it, add Gmail to the accounts of macOS and use Apple Mail and Calendar.
- Outlook has no sign-in inside the app. Add it to the accounts of macOS and use Apple Mail and Calendar. This way is not yet tested with a real account.
- Updates are not automatic. Download the new version, or use `brew upgrade`.

All changes are in the [changelog](https://github.com/sh-arman/DynamicMac/blob/HEAD/CHANGELOG.md), all limits in [LIMITS.md](https://github.com/sh-arman/DynamicMac/blob/HEAD/docs/LIMITS.md).
