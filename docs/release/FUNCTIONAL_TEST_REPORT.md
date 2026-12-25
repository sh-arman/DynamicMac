# Functional test report

State on 25 December 2026, version 1.0.0 (31), commit 0c0edc6. Mac: MacBook Pro 16-inch 2023, M2 Pro, macOS 27.3. This report grows until the release.

| Word | Meaning |
| --- | --- |
| Pass (auto) | An automatic test of the logic passes, 199 in all. Nobody clicked it in this version |
| Pass (click) | The click-through did it on this version, with made-up data on a cloud Mac without a notch, macOS 27 (run 51733338253) |
| Pass (person) | A person did it. The build is named |
| Older | It passed on an older build and was not repeated |
| Open | Not tested |
| Blocked | Something outside the app is missing |
| Unsupported | The app does not do this. See `docs/LIMITS.md` |

| Module | Check | Result |
| --- | --- | --- |
| Start | The app from the DMG starts on empty data, runs 20 seconds and quits without a crash report | Pass |
| Island | States, layout, swipes, notices | Pass (auto). Pass (click) |
| Island | Beside the real notch, two displays, full-screen video | Open |
| Clipboard | Saving, limits, private copies, search, copying again, text in pictures | Pass (auto). Pass (click) |
| Clipboard | Pasting right away into other apps | Open |
| Tray | Dropping, removing, missing files, a failed change is told | Pass (auto) |
| Tray | Dragging from and to Finder, Photos and Mail | Open |
| Music, Spotify | Reading and controlling the players | Open |
| YouTube in Chrome | Title, picture and controls | Pass (person), Arman, build 26. The code that read a removed extension has changed since |
| YouTube in Safari | The same | Open |
| Mail | Reading, filters, answers of Gmail and Outlook made up for the test | Pass (auto) |
| Mail | Gmail with a real account | Blocked. Google refused the sign-in on 24 December. Another try by Arman is needed |
| Mail | Outlook sign-in in the app | Unsupported. The way through macOS: Open |
| Calendar | Events, repeats, time zones, meeting links | Pass (auto) |
| Calendar | Real calendars on this Mac | Blocked. macOS has no permission for it yet |
| System monitor | Readings and their limits | Pass (auto). Pass (click) |
| Notes | Writing, tags, folders, undo, last words before quitting | Pass (auto). Pass (click) |
| Calculator | Formulas, history | Pass (auto). Pass (click) |
| Screenshot | A Retina picture keeps its size | Pass (auto) |
| Screenshot | The button, with the permission of macOS | Fail on Arman's Mac: macOS kept the switch of an older copy with another signature. The app now says what to do. To be repeated |
| Downloads | Progress and notice | Pass (auto). Pass (click) |
| Cleaner | Finding, refusing, moving to the Trash | Pass (auto). Pass (click) |
| Timer | Focus and breaks in turn | Pass (auto). Pass (click) |
| Settings, themes | Saving, restoring, every page drawn in light and dark | Pass (auto). Pass (click) |
| Notifications | Order, quiet hours | Pass (auto). Pass (click) |
| Shortcuts | Assigning, conflicts | Pass (auto). From another app: Open |
| Privacy, About, menu bar, Dock | Pages, texts, icons on and off | Pass (click) |
| Mail, Calendar | The Connect menus open and list their choices | Pass (click) |
| Open at login | | Open. It failed once from a build folder |
| VoiceOver, 8 hours without a break, sleep and wake | | Open |
| macOS 15 and 26 | The app starts and keeps running | Older |
| macOS 14, Intel | | Open |
