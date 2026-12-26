# Install DynamicMac

You need macOS 14 or later, on Apple silicon or Intel.

1. Open the DMG and drag DynamicMac to the Applications folder. Then eject the DMG.
2. Or use [Homebrew](https://brew.sh), and press y when it asks whether to trust this app:
   `brew install --cask sh-arman/dynamicmac/dynamicmac`

## Open it the first time

<img src="images/first-open.webp" width="220" alt="The warning of macOS: DynamicMac.app Not Opened, with the buttons Move to Trash and Done">

macOS shows "DynamicMac.app Not Opened" and says that Apple could not verify it. This does not mean that malware was found. DynamicMac is free and open source, and Apple checks only apps from paid developer accounts.

1. Open DynamicMac. In the warning, press **Done**. Do not press **Move to Trash**, because that removes the app.
2. Open **System Settings > Privacy & Security** and scroll down to **Security**.
3. Next to DynamicMac, press **Open Anyway** and confirm with your Mac password or Touch ID.

You do this once. The button is there for about an hour after you tried to open the app. If you don't see it, open the app again and go back to that page.

The steps follow Apple's page [Open a Mac app from an unknown developer](https://support.apple.com/guide/mac-help/mh40616/mac). Do this only with a copy from the official page of DynamicMac. If you want to be sure, build the app yourself, as [CONTRIBUTING.md](../CONTRIBUTING.md) shows.

## Check the download

The release page lists a SHA-256 checksum. This prints the one of your file, and both must be the same:

```sh
shasum -a 256 ~/Downloads/DynamicMac*.dmg
```

## Update

Quit DynamicMac, then replace the app in Applications with the new one. macOS may ask you to press Open Anyway again.

With Homebrew, use `brew upgrade --cask dynamicmac`. It normally keeps your Open Anyway. Your data and connections stay either way. The first update from 1.1.2 or before asks once whether to continue with them.

## Remove

1. In DynamicMac, open Settings, Advanced and press **Uninstall DynamicMac…** (in 1.1.2 under General). It deletes your history, notes, tray, settings and sign-ins for good, asks Google to end its access, and shows the app in Finder.
2. Move the app to the Trash. If you installed it with Homebrew, run `brew uninstall --cask dynamicmac` instead.

If you only do step 2, your data stays, because macOS tells an app nothing when it is thrown away. If you install DynamicMac again, it asks whether to continue with that data or to start fresh.

To start again without removing the app, use **Reset Everything…** on the same page.

To clean up after an app that is already gone:

1. In Finder, press Shift-Command-G, enter `~/Library/Containers` and move the folder of DynamicMac to the Trash. In Terminal it is called `io.github.sh-arman.DynamicMac`.
2. In Keychain Access, search for `DynamicMac Accounts` and delete what you find.

macOS keeps its own list of permissions, and no app can clear it. A remembered permission does not mean that data is left. Turn them off in System Settings, Privacy & Security, or run Apple's command `tccutil reset All io.github.sh-arman.DynamicMac` in Terminal. [PERSISTENCE_AUDIT.md](release/PERSISTENCE_AUDIT.md) lists everything that is stored, and where.

## Problems

| What you see | What to do |
| --- | --- |
| No Open Anyway button | Open the app once more, then look again within the hour |
| The app is gone after the warning | Move to Trash was pressed. Put it back from the Trash, or install it again: `brew reinstall --cask dynamicmac` |
| "DynamicMac is already running" | Another copy is open. Quit it from its icon in the menu bar |
| No icon in the menu bar or the Dock | Open DynamicMac from Applications again. Its window opens |
| Pasting right away does nothing | Allow DynamicMac in System Settings, Privacy & Security, Accessibility. If it is already on after an update, turn it off and on |
| A screenshot does not work | Allow Screen Recording in the same place, then open DynamicMac again. If it is on already, remove DynamicMac from that list with − and take a screenshot again |
| Clips are missing | See Settings, Privacy. The history may be paused, the app you copied from ignored, or macOS may block reading the clipboard |
| YouTube has no buttons | Turn on Allow JavaScript from Apple Events in the browser. Settings, Permissions shows where |
| Gmail does not let you in | Google has not checked the app yet and lets only a limited number of people in. In Connect, choose Gmail and follow the steps for your Mac's own accounts |
| The island is missing | Check Settings, Island. Each display has its own switch, and the island stays away from full-screen apps unless you allow it |
