# Functional test report

State on 26 December 2026, version 1.2.0 (47), commit a0590aa. Mac: MacBook Pro 16-inch 2023, M2 Pro, macOS 27.3. The app in the release is built from this code; later commits change documents only.

| Word | Meaning |
| --- | --- |
| Pass (auto) | An automatic test of the logic passes, 222 in all. Nobody clicked it in this version |
| Pass (click) | The click-through did it on this version, with made-up data on a cloud Mac without a notch, macOS 27 (run 51918707389) |
| Pass (person) | A person did it. The build is named |
| Older | It passed on an older build and was not repeated |
| Open | Not tested |
| Blocked | Something outside the app is missing |
| Unsupported | The app does not do this. See `docs/LIMITS.md` |

| Module | Check | Result |
| --- | --- | --- |
| Start | The app from the DMG starts on empty data, runs 20 seconds and quits without a crash report | Pass on Arman's Mac with a test copy of build 47 |
| Start | The warning of macOS at the first opening, then Open Anyway | Pass (person), Arman, 1.1.1 from Homebrew |
| Island | States, layout, swipes, notices | Pass (auto). Pass (click) |
| Island | Beside the real notch, two displays, full-screen video | Open |
| Island | The Overview layout, and the dashboard with the same cards | Pass (click), without connected accounts. With made-up mail and events: seen in drawn pictures |
| Window | Every page and its options, light and dark, 920 and 1080 points wide | Seen in drawn pictures. Cleaner with options: Pass (click) |
| Window | No blue frame around Command Search on opening | Pass (person), Arman, 1.1.1 build 43 |
| Clipboard | Saving, limits, private copies, search, copying again, text in pictures | Pass (auto). Pass (click) |
| Clipboard | A copy shows soon, a click shows "Copied" | Pass (person), Arman, 1.1.1 build 43 |
| Clipboard | Pasting right away into other apps | Open |
| Tray | Dropping, removing, missing files, a failed change is told | Pass (auto) |
| Tray | Dragging from and to Finder, Photos and Mail | Open |
| Music, Spotify | Reading and controlling the players | Open |
| YouTube in Chrome | Title, picture and controls | Pass (person), Arman, build 26 |
| YouTube in Chrome | Shows soon after a start | Pass (person), Arman, 1.1.1 build 43 |
| YouTube in Safari | The same | Open |
| Mail | Reading, filters, answers of Gmail and Outlook made up for the test | Pass (auto) |
| Mail | Scrolling through read and unread mail, loading older mail | Pass (auto) with made-up mail. With real mail, and with a swipe in the island: Open |
| Mail | First words of messages from Apple Mail | Pass (auto) with made-up mail. With the real Mail app: Open |
| Mail | Gmail with a real account, signing in inside the app | Pass (person), Arman, 1.1.1 build 43, with the new project at Google |
| Mail | Outlook sign-in in the app | Unsupported. The way through macOS, for Outlook and Gmail: Open |
| Calendar | Events, repeats, time zones, meeting links | Pass (auto) |
| Calendar | Real calendars on this Mac | Events and mail show. Pass (person), Arman, 1.1.1. Adding and changing real events: Open |
| System monitor | Readings and their limits | Pass (auto). Pass (click) |
| System card | Battery level and state | Pass (auto). Compared with `pmset` once at 80%, plugged in. Unplugging and charging live: Open |
| System card | Clean, before the folder is allowed | Pass (click) |
| System card | A real clean of app caches and old logs | Open. The same moves pass automatically with made-up files |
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
| macOS 15 and 26 | The app starts and keeps running for 15 seconds | Pass (auto), run 51881676185 |
| macOS 14, Intel | | Open |
| Connections | New data connects nothing, each service has Connect and Disconnect | Pass (auto). Pass (click), 1.2.0 build 47 |
| Connections | Disconnecting a real Gmail account, with the answer of Google | Open. Pass (auto) with made-up answers |
| Installing again | Continue, Start Fresh, a newer version | Pass on Arman's Mac with a test copy and made-up data, build 47 |
| Reset Everything, Uninstall | | Pass on Arman's Mac with a test copy and made-up data, build 47. Pass (click). With the real app: Open |
