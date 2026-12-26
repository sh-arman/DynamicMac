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

The checksum is in the `.sha256` file.

### Open it the first time

macOS shows "DynamicMac.app Not Opened" and says that Apple could not verify it. This does not mean that malware was found. DynamicMac is free and open source, and Apple checks only apps from paid developer accounts.

1. Open DynamicMac. In the warning, press **Done**. Do not press **Move to Trash**, because that removes the app.
2. Open **System Settings > Privacy & Security** and scroll down to **Security**.
3. Next to DynamicMac, press **Open Anyway** and confirm with your Mac password or Touch ID.

You do this once. After an update from a new DMG, macOS may ask again. If you don't see Open Anyway, open the app again and go back to that page. [The install guide](https://github.com/sh-arman/DynamicMac/blob/HEAD/docs/INSTALL.md) has more help.

## Works with

macOS 14 or later, on Apple silicon and Intel. Used by hand on macOS 27.3 with an M2 Pro. macOS 14 and Intel are untested.

## Good to know

- Controls for YouTube need a setting in the browser. The Permissions page shows where.
- Google has not verified the Gmail sign-in inside the app. It shows a warning and works for a limited number of people. To avoid it, add Gmail to the accounts of macOS and use Apple Mail and Calendar.
- Outlook has no sign-in inside the app. Add it to the accounts of macOS and use Apple Mail and Calendar. This way is not yet tested with a real account.
- Updates are not automatic. Download the new version, or use `brew upgrade`.

All changes are in the [changelog](https://github.com/sh-arman/DynamicMac/blob/HEAD/CHANGELOG.md), all limits in [LIMITS.md](https://github.com/sh-arman/DynamicMac/blob/HEAD/docs/LIMITS.md).
