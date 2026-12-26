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

With Homebrew, use `brew upgrade --cask dynamicmac`. It normally keeps your Open Anyway. Your data stays either way.

## Remove

Quit DynamicMac and move it from Applications to the Trash, or run `brew uninstall --cask dynamicmac`.

Your data stays on the Mac, so a new installation continues where you left off, with mail and calendar still connected. To remove everything:

1. Before you remove the app, sign out of Gmail in Mail. This deletes its key from your Keychain. If the app is already gone, open Keychain Access, search for `DynamicMac Accounts` and delete that entry.
2. Remove the app as above.
3. In Finder, press Shift-Command-G, enter `~/Library/Containers` and move the folder of DynamicMac to the Trash. It holds your clipboard history, notes, tray and settings, and cannot be brought back once the Trash is empty. In Terminal the folder is called `io.github.sh-arman.DynamicMac`.
4. To take back its permissions, such as Calendar and Accessibility, run this in Terminal:
   `tccutil reset All io.github.sh-arman.DynamicMac`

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
