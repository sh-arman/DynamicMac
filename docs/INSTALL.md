# Install DynamicMac

You need macOS 14 or later, on Apple silicon or Intel.

DynamicMac is free and has no paid Apple developer account, so Apple has not checked it. macOS says so the first time you open it. This is what you do once:

1. Open the DMG and drag DynamicMac to the Applications folder. Then eject the DMG.
2. Open DynamicMac. macOS says that it could not check the app. Press **Done**, not the blue **Move to Trash**, which removes the app.
3. Open System Settings, then Privacy & Security, and scroll down to Security.
4. Press Open Anyway next to DynamicMac. The button is there for about an hour after you tried to open the app.
5. Confirm with your password or Touch ID, and press Open Anyway once more.

The steps follow Apple's page [Open a Mac app from an unknown developer](https://support.apple.com/guide/mac-help/mh40616/mac). Do this only with a copy from the official page of DynamicMac. If you want to be sure, build the app yourself, as [CONTRIBUTING.md](../CONTRIBUTING.md) shows.

## Check the download

The release page lists a SHA-256 checksum. This prints the one of your file, and both must be the same:

```sh
shasum -a 256 ~/Downloads/DynamicMac*.dmg
```

## Update

Quit DynamicMac, then replace the app in Applications with the new one. Your data stays. macOS may ask you to press Open Anyway again.

## Remove

1. Quit DynamicMac and move it from Applications to the Trash.
2. To delete your history, notes, tray and settings too, move this folder to the Trash. It cannot be brought back once the Trash is empty.
   `~/Library/Containers/io.github.sh-arman.DynamicMac`
3. If you signed in to Gmail, sign out in the app before you remove it. That also deletes its key from your Keychain.

## Problems

| What you see | What to do |
| --- | --- |
| No Open Anyway button | Open the app once more, then look again within the hour |
| "DynamicMac is already running" | Another copy is open. Quit it from its icon in the menu bar |
| No icon in the menu bar or the Dock | Open DynamicMac from Applications again. Its window opens |
| Pasting right away does nothing | Allow DynamicMac in System Settings, Privacy & Security, Accessibility. If it is already on after an update, turn it off and on |
| A screenshot does not work | Allow Screen Recording in the same place, then open DynamicMac again. If it is on already, remove DynamicMac from that list with − and take a screenshot again |
| Clips are missing | See Settings, Privacy. The history may be paused, the app you copied from ignored, or macOS may block reading the clipboard |
| YouTube has no buttons | Turn on Allow JavaScript from Apple Events in the browser. Settings, Permissions shows where |
| Gmail does not let you in | Google has not checked the app yet and lets only a limited number of people in. In Connect, choose Gmail and follow the steps for your Mac's own accounts |
| The island is missing | Check Settings, Island. Each display has its own switch, and the island stays away from full-screen apps unless you allow it |
