# DynamicMac 1.2.0

- **Nothing connects by itself.** Calendar, Mail, music and YouTube each wait for your click, also when macOS still remembers the permission from an earlier copy.
- **Connected Accounts:** one page with every account and app, its state and a Disconnect button. After Gmail, it says whether Google confirmed the end of the access.
- **Reset or uninstall:** Settings, Advanced has Reset Settings, Reset Everything and Uninstall DynamicMac, and a check-up.
- **Installed again?** DynamicMac asks whether to continue with your earlier data or to start fresh.

After this update DynamicMac asks that question once. Continue with My Data keeps everything. It also asks once whether to keep your Gmail sign-in. Keep needs the password of your Mac, Sign In Again does not.

macOS keeps the permissions you gave, also after an uninstall. You can turn them off in System Settings, Privacy & Security.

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
