# Testing

| Level | Tool | Covers |
| --- | --- | --- |
| Unit and integration | Swift Testing, in the package | Logic, real SQLite in temporary folders, view models with fake services |
| UI | XCUITest, in `UITests` | One walk through welcome, copying, history, search, island, settings and quit |
| Performance | Instruments | The targets below |
| Manual | The script below | Anything that depends on real windows, displays, permissions or other apps |

Commands are in `CLAUDE.md`. CI runs formatting, package tests, the UI walk and a release build on macOS 27, on pull requests and when started by hand.

## Targets

With a release build on a real Mac.

| Measure | Target |
| --- | --- |
| Idle CPU | Under 0.5% average over 10 minutes |
| Idle memory with 10,000 clips | Under 150 MB |
| Copy to saved | Under 1 second for text, 2 seconds for a 20 MB image |
| Hover to first frame | Under 50 ms |
| Search over 10,000 clips | Under 50 ms at the 95th percentile |

## Rules

- Tests never use the general pasteboard or the real data folder. UI tests pass `--temporary-data`.
- Every bug fix starts with a failing test when the bug can be reproduced in one.
- Record the Mac model, macOS version and result for every manual run.

## Manual script

Record a result for each step. Nothing below is proved by CI.

**Island**
1. On a notched Mac, the closed island is invisible. Resting the pointer on the notch opens it. Moving away closes it.
2. Menu bar items beside the notch can still be clicked while the island is closed.
3. Opening the island does not take the keyboard from the app in front.
4. Start a timer. The time shows beside the notch.
5. Connect and remove a display. Each display follows its own setting, and an open island stays open.
6. Turn on Reduce Motion, then Reduce Transparency. The island fades, then turns solid.
7. Open a full-screen video. The island stays away unless the setting allows it.
8. Press Escape or the close button with the pointer on the notch. The island stays closed until the pointer has left.
9. Pin the island and click elsewhere. It stays. Unpin it and click elsewhere. It closes.
10. Start a 5-minute timer and keep the island open. "Time is up" appears inside it.
11. Drop a file from Finder on the desktop below the closed island. It lands on the desktop.
12. Play music and start a timer. The timer and the cover with moving bars sit on the two sides of the notch. Swipe sideways with two fingers: they swap.
13. Swipe down on the island, then sideways, then up. It opens, changes the tab and closes. In the clipboard list, a swipe scrolls the list instead.
14. Open the island while music plays. The small cover grows into the large one, without a jump or a second cover.
15. Skip to the next song. Its cover and title appear for a moment. After turning that off in the Now Playing options, they do not.
16. Choose each preset under Settings, Layout. The island shows it for a moment. Custom brings your own arrangement back, also after a restart.
17. Drag a feature between two others. A line shows where it lands. Drag it to "Not in the island", then back.

**Settings**

1. Turn the Dock icon off under Settings, General. The icon goes and the window stays. Turn it on again. One icon appears, and the menus at the top of the screen work.
2. Right-click the Dock icon. Clipboard History, Open Island and Settings each work.
3. Turn both icons off and quit from General. Open the app from Applications while it runs: settings appear.
4. Change a timer button and turn off its sound. The card and the end of the timer follow. Press Focus on the timer card: the break starts by itself.
5. Set the tray to remove items after 1 day. After a day, unpinned items are gone and the original files are still there.
6. Pause and resume the clipboard under Privacy.

**Clipboard**

1. Copy text, an image and a file in Safari, Notes, Finder and Xcode. Each appears once, with the right app.
2. Copy a password from a password manager. It does not appear.
3. Press the history shortcut. The island opens at its Clipboard page, above the app in front. Type, press Return. The clip is on the clipboard.
4. Turn on pasting right away and allow Accessibility. Return pastes into the app in front.
5. Set Paste from Other Apps to Ask, then Deny. Settings explains what to do, and Save Current Copy Now still works.
6. Force quit and open the app. The history is still there.

**Tray and capture**

1. Drag files from Finder toward the top of the screen. The tray opens. Drop them, then drag several into another folder. The originals stay where they were.
2. Drag a photo from Photos and a message from Mail.
3. Quit, open the app and drag a file out again.
4. Choose the screenshot folder, take a screenshot and search for a word in it.
5. Under Settings, Downloads, choose the Downloads folder. Download a large file in Safari and one in Chrome. The percentage shows beside the notch, and a notice with Show comes at the end.
6. Under Settings, Notifications, set New mail to Beside the notch and Copies to Off. Send yourself a mail and copy something.
7. Turn on quiet hours around the current time. No mail notice comes. A timer still ends with a notice.
8. Take a screenshot from the island. macOS asks for Screen Recording the first time. Paste it into Notes: it has the size it had on the screen. Copy text from the screen with ⌃⌥T.

**Droplets and system**

1. Connect Calendar, Mail and Now Playing. Each asks once and works after you allow it.
2. Play a YouTube video in Chrome without any setup. The title and the picture show within a few seconds. Open Settings, Permissions: every row says what is true, and each button leads to the place it names. Turn on the controls there. The card then shows the channel, the time and the buttons, and pause, skip, seek and volume work. Turn Pictures of videos off: the picture goes, and no request leaves the Mac.
3. Play a YouTube video in Chrome, then in Safari, first with Allow JavaScript from Apple Events off. The title shows within a few seconds, and a click on the card closes the island and brings that tab forward, also from another tab, window or space. Show Me under Permissions brings the browser forward with a note beside the notch, and once the setting is on, the note changes and the card has its buttons. Play another video: the card follows. Pause it in Chrome: the card leaves the island within about a second. After a pause from elsewhere, such as a media key while another app is in front, Chrome tells only after 10 seconds. Switch to another tab while the video plays: the card stays. Open several YouTube tabs and repeat. With the setting on, pause, skip and seek work, and a video paused from the island stays there for 2 minutes.
4. Create an event with a Zoom or Meet link that starts in 6 minutes. A reminder with Join appears.
5. Switch the calendar card to Day, Week and Month. Pick a day, turn the month, close and open the island: it is back at today.
6. Open Notes, start a note, type and move the pointer away: the island stays open. Click elsewhere, open it again: the note is there. Delete it and press Undo.
7. Connect Gmail and Outlook on the card or under Settings. The mail and the events of both show. Send yourself a message: it shows, and stays unread. Turn off the mail of one account: its events stay. Change the default, sign out, and check that the account is gone.
8. Open DynamicMac from the menu. In a calendar made for the test, add an event with a double click in the week, move it, make it repeat every week with a reminder and in another time zone, then change and delete only one of the repeats. An event with guests offers no Edit. Resize the window.
9. Press ⌃⌥K. Type a page, a formula and the word of a note. Return opens or copies it.
10. In Notes, write a tag, make a folder, and show the note formatted. Copy a password from a password manager: Insert Copied Text does nothing.
11. Open the System Monitor from the main window and compare it with Activity Monitor.
12. Drag an app from Finder to the island. It joins Apps and opens with a click.
13. Turn on Open at login, log out and in again.
14. Move through settings and the history with VoiceOver.
15. Leave the app running for 8 hours. Compare its memory and CPU with the targets.

**Cleaner**

1. Make a test folder in your home folder with a file of 600 MB and a few small ones. Allow it for Large files and press Scan. Only the large file shows, not selected.
2. Select it, press Move to Trash and then Cancel: nothing happens. Confirm: it is in the Trash. Put it back from there.
3. Allow the caches and the logs. The panel opens at the right folder, and another folder is refused. Caches of open apps are missing in the list.
4. Scan, change one of the found files, then clean: that file is left in place with a reason.
5. Quit and open the app: the folders are still allowed.

## Versions

| macOS | Checked |
| --- | --- |
| 27.0.1, virtual machine | Package tests, UI walk, release build |
| 27.3, MacBook Pro 16-inch 2023 (M2 Pro) | 74 package tests, release build, AppleScripts for Safari, Chrome, Music and Mail compile |
| 27.3, the same Mac, build 24 | YouTube in Chrome with Allow JavaScript from Apple Events on: works, reported by the owner on 23 December 2026. Not itemized: which buttons were tried |
| 26.7.3 and 15.8.3, virtual machines | The release build starts and keeps running |
| 14 | Nothing. The compiler checks that newer APIs are guarded, but no GitHub machine was available. |

Virtual machines have no notch. Intel builds are produced but untested.

### One window, mail and power

1. Go through every line of the sidebar, then every line of the settings. There is never a second DynamicMac window.
2. Open Mail. The Connect menu lists Gmail, Outlook and Apple Mail once. Connect Gmail, sign out in the same menu, sign in again. Filter by unread, important and account, and search. Read a message elsewhere: its dot goes at the next check.
3. Turn on low-power mode under Settings, Performance. Backgrounds become solid and the bars beside the notch stand still. Turn it off: everything is as before.
4. Open the System Monitor, then cover the window or put it in the Dock. After a few seconds DynamicMac takes less than 1% of a core in Activity Monitor.

### Installing, removing and starting over

Automatic, on made-up data: `newDataConnectsNothing` (B), `anUpdateKeepsDataAndConnections` (C), `aReinstalledCopyIsNoticed`, `afterErasingTheNextStartIsTheFirst` (A, D), `aPermissionAloneOrASwitchAloneIsNoConnection` (E), `signingOutSaysWhatTheProviderAnswered`, `keysWithoutTheirDataAreRemoved`, `aDamagedDatabaseIsReported`, and in the UI tests `testNothingConnectsByItself`, `testResetEverything` and `testUninstall`.

By hand, with a build that has another bundle ID, or on a Mac whose data may go:

1. **A, removed in Finder.** Move the app to the Trash, install the same version, open it. It asks before anything connects. Continue: everything is there. Repeat with Start Fresh: the welcome screen comes, and no account, clip or connection is left.
2. **B, new.** On a Mac without data, open the app. No question, and macOS asks for no permission until you press a Connect button.
3. **C, update.** Install a newer version with Homebrew and by hand. No question, and everything is there.
4. **D, Reset Everything.** The app quits and opens again with the welcome screen. Google's page of connected apps no longer lists DynamicMac.
5. **E, permissions.** Turn Calendars and Automation off in System Settings. Connected Accounts says so, and the button leads there. Turn them on again.
6. **Disconnect.** Disconnect each service. Its content leaves the cards at once and does not come back after a restart.
7. Without an internet connection, disconnect Gmail. DynamicMac says that Google did not confirm it, and offers the page.
