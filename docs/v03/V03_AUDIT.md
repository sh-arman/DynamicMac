# DynamicMac 0.3: audit

23 December 2026. Nothing in the project was changed for this audit.

## The short version

- **Nothing in the app is simulated or UI-only.** What exists is real, but several integrations have never been run with a real account, app or browser.
- **The island is the weakest part, as you said.** It resizes its window on every open and close, swaps three separate layouts instead of morphing one, and has square top corners, so it cannot look like it grows out of the notch. Details are in `V03_BUG_REPORT.md`.
- **The worst functional bug is hidden.** A timer or meeting reminder that arrives while the island is open is lost for good.
- **By my estimate, about a third of what 0.3 asks for exists.** Most of the new modules, the live activity system and the cleaner do not.
- **Three requests are not possible as written:** reading other apps' notifications, GPU use or temperatures in degrees through public APIs, and starting Mole directly from an app in Apple's sandbox.

## What was audited

| Version | State |
| --- | --- |
| 0.2.0 on your Mac (`713e574`) | Design system and Custom appearance. 77 tests passed on your Mac |
| 0.2 settings work on the branch (`3d9e480`) | Finished, paused, **not on your Mac**. 86 tests exist. 85 ran and passed, and the last one was added after that run. The automated walk through all 18 pages passes |

Your brief assumes 67 tests and an older app. The branch already covers these parts of it: hiding the menu bar icon, start options, reset, the privacy page with permissions and stored data, a history size limit, content types to skip, YouTube and YouTube Music switches, build number, licenses, and a privacy policy. I suggest keeping this work and releasing it with milestone 1.

## Measured on your Mac, read only

MacBook Pro, macOS 27.3, release build of 0.2.0, running for 28 minutes.

| What | Result |
| --- | --- |
| Processor over 30 seconds | 0.0, 0.3, 0.6 and 6.4%. I cannot say whether someone was using it at the last reading |
| Memory | 135 MB, highest 267 MB. 83 MB of it are small allocations |
| Threads | 8 to 9 |
| Leaks | None found, but the release build blocks this check, so it proves nothing |
| Crashes and hangs in the last 2 hours | None reported |
| Repeated system warning | A security check runs on the main thread, 8 times at each start |
| Windows | One island window, 160 by 28 points. The notch is 160 by 27.5 |
| Permissions in the app | Sandbox, chosen files read-only, calendars, and control of Music, Spotify, Safari, Chrome and Mail |
| Mole | 1.69.0, installed by hand, not through Homebrew |

Your Mac's Mole was only asked for help, status, lists and previews. Nothing was cleaned. The previews added lines to Mole's own log and replaced its last preview list.

This is the starting point for later comparisons. Music, clipboard, open-island and frame-rate measurements are still missing, because they need someone to use the app. Milestone 1 begins with them.

## What works well and should stay

- Clipboard history, search, privacy filters and storage. This is the best tested part.
- File tray, with copies that survive a restart.
- One direction of module dependencies, one owner for stored data, one third-party package.
- The sandbox. The app has no network access, no administrator rights and no broad file access.
- The appearance store, which already saves, resets and previews live.

## Feature status matrix

**Classes.** *Functional*: real and checked. *Partial*: real, but covers part of the request. *Built, not proven*: real code that nobody has run with a real account, app or permission. I use this extra class because "fully functional" would be a claim without evidence. *Not implemented*: no code. *Not possible*: macOS offers no public way. No feature is Simulated or UI-only.

### Island

| Feature | Class | Existing implementation | Current problems | Required changes | Test requirements |
| --- | --- | --- | --- | --- | --- |
| Open and close animation | Broken | Spring on the outer size, content fades | Window resizes around it, content does not morph (W1 to W4) | One steady window, one view that morphs | Transition tests, slow-motion recording on your Mac |
| Notch look | Partial | Black strip at notch height | Square top corners, no curve into the menu bar | New shape with concave top corners | By eye on your notch |
| Floating pill without a notch | Functional | Pill under the top edge | Same animation faults | Same shape system | Layout tests, external display |
| State machine | Partial | 3 states plus flags, tested | State is spread over 9 places (S1) | One machine with the 8 states of the brief | Every transition, interruptions, random event sequences |
| Hover | Partial | 140 ms to open, about 400 ms to close | Fixed values, may reopen after Escape (S3) | Settings, re-arm only after the pointer has left | State tests with a test clock |
| Pin open | Partial | A click holds it open until a click elsewhere | No pin button | Pinned state | State tests |
| Several activities at once | Not implemented | First module with something to say wins | Others are invisible | Activity center | Priority, overlap, expiry |
| Notices | Broken | Timer, meeting, mail, copies, tray | Lost while open, replace each other, shown on all displays | Queue in the activity center | Queue tests |
| File drag opens the tray | Functional | Global drag watch, drop on the island | Real Finder drags not recorded | Keep, connect to the new machine | By hand |
| Music, screenshot, download, clipboard events | Partial | Copies and tray notices only | No event for a new track, screenshot or download | Add as activities | Per source |

### Layout and modules

| Feature | Class | Existing implementation | Current problems | Required changes | Test requirements |
| --- | --- | --- | --- | --- | --- |
| Module library with drag and drop | Partial | Real drag in, out and around | Names only, no previews, no insertion line, no module settings | Library with live previews | Real mouse drag in the UI walk, restart |
| Layout editor | Partial | Order, two widths, on and off | No size, position, spacing, delay or speed | Layout model with live preview | Each value persists and changes the island |
| Presets | Not implemented | – | – | 6 presets and saved custom ones | Apply, save, delete, restore |
| Now Playing | Built, not proven | Music and Spotify apps, YouTube in Safari and Chrome | See Music below | One player view with artwork | Real playback |
| Clipboard, File Tray | Functional | Tabs in the island | – | Compact previews | Exist |
| Calendar | Built, not proven | Next events, join links, reminders | No current event or time left | Full calendar in the main app | Time zones, repeated events |
| Meeting | Partial | Link and Join inside Calendar | No module of its own | Separate module | Provider detection |
| Timer | Functional | Countdown, pause, sound | End notice can be lost (N1) | Fix, more presets | Exist, add lost-notice test |
| Battery | Functional | Percentage, charging | No health | Add health if public data has it | Desktop Mac without battery |
| Apps, Stay Awake | Functional | – | Not in your list, but they work | Keep | Exist |
| Pomodoro, Notes, Calculator, System Monitor (with CPU, memory, network) | Not implemented | – | – | New | See `V03_TEST_PLAN.md` |
| Downloads | Not implemented | – | Needs a folder you choose. Progress of a browser download has no general public API | Shows finished downloads | Fake folder |
| Screenshot, OCR | Partial | Folder watching, text recognition, copy text from screen | Not a module, Screen Recording never tested by hand | Module and activity | By hand |
| Gmail, Outlook | Not implemented | Unread mail through the Mail app only | No accounts, no network access | Sign-in, sync, notices | Expiry, disconnect, real accounts |
| Notifications module | Not possible for other apps | – | No public API reads other apps' notifications | DynamicMac's own activities only | – |
| GPU module | Not possible with public APIs | – | Percentage only through undocumented keys | "Not Available" | – |
| Weather | Not implemented | – | Needs network and location. Apple's weather service needs a paid account | Later, after network is approved | – |
| AI Usage | Not implemented | – | No common source. Each service needs its own key or files you choose | Define one real source first, or leave out | – |
| Developer Tools | Not implemented | – | The brief does not say what it contains | Your input needed, not needed before milestone 11 | – |
| Cleaning | Not implemented | – | See Clean and Optimize | – | – |

### Music sources

| Source | Class | Current problems | Required changes |
| --- | --- | --- | --- |
| Apple Music, Spotify app | Built, not proven | Spotify is not on your Mac. No Spotify cover. A slow answer can freeze the app for up to 2 seconds | Move the calls off the main thread, real test |
| YouTube and YouTube Music in Chrome and Safari | Built, not proven | Needs a developer setting in each browser. Depends on YouTube's page structure | Browser extension |
| Spotify web player | Not implemented | – | Same extension |
| Any other app | Not possible for titles | Apple closed the only interface to other apps in macOS 15.4 | Optional "audio is playing" sign without a title |
| Visualizer | Not implemented | – | Real one needs the audio capture permission (macOS 14.4 or later). Otherwise a plain playing animation, not presented as sound analysis |

### System, cleaning, apps, settings

| Feature | Class | Existing implementation | Current problems | Required changes | Test requirements |
| --- | --- | --- | --- | --- | --- |
| CPU, memory, disk space, network, thermal state | Not implemented | – | – | Small sampler with public calls | Known inputs, cost of sampling |
| Disk activity, top processes | Not implemented | – | The sandbox blocks the process list, and may block disk counters | Prove first, otherwise "Not Available" | – |
| Clean and Optimize | Not implemented | – | Sandbox, see `V03_ARCHITECTURE.md` | Own cleaner for folders you allow, Mole as an optional partner | Temporary folders only, never real data |
| App uninstaller | Not implemented | – | Needs App Management permission | Move to Trash after confirmation | Fake apps |
| Full calendar, Notes, Calculator | Not implemented | – | – | Milestone 8 | Parser, storage and time zone tests |
| Google and Outlook calendars | Built, not proven | Through the accounts already on the Mac | Not a direct sign-in | Keep this way, see plan | Real account |
| Dock icon on and off | Not implemented | The app never shows a Dock icon | – | One switch | By hand, never both hidden without a way back |
| Menu bar icon on and off | Functional on the branch | Switch, and opening the app again shows Settings | Reopening not tested with a hidden icon | Test it | By hand |
| Appearance: light, dark, system, custom | Functional | 77 tests and pictures | No blur amount, because macOS has no public control | Keep, tune the island | Exist |
| Settings | Partial | 18 pages on the branch | Text runs under the title, focus ring on the wrong row | Fix, add pages when their feature exists | UI walk |
| About | Partial | Build, description, licenses, policy on the branch | Email addresses missing | Shajedul Hasan Arman, both addresses | UI walk |
| Command palette | Not implemented | – | Needed so that everything can be reached | Search over pages and actions | Matching tests |
| Accessibility | Partial | Labels, Reduce Motion, Reduce Transparency | VoiceOver never tested | Full pass | By hand |

## The three references

- **Notchy** shows what you want: one black body with curves that flow into the top edge, artwork and a visualizer beside the notch, several activities side by side, and cards of different heights. Part of its feature list depends on private interfaces and Full Disk Access, which we will not use.
- **Droppy and Supaste** confirm the direction of tray, modules and clipboard, which exist.
- **Mole** is a command-line tool under GPL-3.0. It states that apps offered as "Mole-based" are not connected to it, so its name appears only as a tool you can connect, never as our feature or branding.
