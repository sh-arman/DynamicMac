# DynamicMac 0.3: implementation plan

Your twelve milestones stay, in your order. No code changes before you approve.

## How each milestone ends

Plan, small changes, all tests, review for bugs and security, a build on your Mac, updated documents, and a short report with three parts: run, seen by a person, untested. The next one starts only when nothing serious is open.

## Milestones

| # | Milestone | Done when | Needs from you |
| --- | --- | --- | --- |
| 1 | **Island foundation.** State machine, steady window, notice queue, scripts off the main thread, sleep. Finish and ship the paused settings work with its two visual faults fixed | N1, N2, S1, S3, W1, W4 to W9, P1, P2, P6, P7, U1, U2 closed. 100 openings with one window. Recording from your Mac | A look at the result |
| 2 | **Island design.** New shape, real morph, minimal, compact and expanded, player, two activities, pin, card heights | You are happy with it on your notch | Your judgment |
| 3 | **Layout editor and module library.** Presets, live preview, module settings | Drag, reorder, remove, restart, restore | – |
| 4 | **Appearance, settings, Dock and menu bar** | Every control has an effect, no way to lock yourself out | – |
| 5 | **Music.** Safari and Chrome extensions, Spotify web, priority, visualizer | Each source played, paused and skipped by hand | Paid Apple account, Chrome Web Store account |
| 6 | **System monitor** | Values compared with Activity Monitor, cost measured | – |
| 7 | **Clean and Optimize** | A full run in a test folder, then with your confirmation on real data | Approval of write access to chosen folders |
| 8 | **Calendar, Notes, Calculator, main window, command palette** | Create, change and delete a test event | Approval to change calendar events |
| 9 | **Gmail, Outlook, meetings** | Real accounts connected and disconnected | Network access, Google and Microsoft registrations |
| 10 | **Activities.** Quiet hours, levels, screenshot, download | No flood with ten events at once | Downloads folder, if wanted |
| 11 | **About, privacy, accessibility, polish** | VoiceOver pass, policy matches the app | Meaning of "Developer Tools" and "AI Usage" |
| 12 | **Performance, full test, release** | All targets measured, open points listed | Signing for a public release |

Milestones 1 to 4, 6 and 8 can go ahead without any account.

## Milestone 1 in detail

| Step | Files |
| --- | --- |
| Remove the temporary picture steps from the automated check | `.github/workflows/ci.yml` |
| Failing tests first: lost notice, reopening after Escape, one window after 100 openings | `Tests/IslandKitTests` |
| Small test for the steady window and clicks beside it, on your Mac | Temporary, not kept |
| State machine with eight states and a test clock | `IslandMachine.swift` |
| Window and transitions follow the machine | `IslandController.swift`, `IslandPanel.swift`, `IslandManager.swift` |
| Activity queue in place of single notices | `DropletKit`, `CalendarDroplet`, `MailDroplet`, `TimerDroplet` |
| Player and mail questions in the background, pause while asleep | `Automation.swift`, `MusicDroplet`, `MailDroplet` |
| Title bar and focus ring in Settings, the two email addresses in About | `SettingsView.swift`, `AboutPage.swift` |
| Measure again in the same way as this audit | – |

The look stays almost the same in this milestone. That keeps a fault in the foundation apart from a matter of taste.

## Changes I suggest to the brief

| Brief | Suggestion | Why |
| --- | --- | --- |
| Google and Outlook calendars by direct sign-in | Keep reading them through macOS | It covers both, updates live and avoids a Google review. Direct sign-in can follow with milestone 9 if you want it |
| Gmail sender and subject | Unread count first, then sender and subject for your own use | Google limits unverified apps with this access to 100 people |
| 28 modules at once | Each with its milestone. Spotify, YouTube and YouTube Music share one player with three sources | No empty modules |
| GPU, temperatures | "Not Available" and the thermal level | Public APIs only |
| Weather, AI Usage, Developer Tools | Last, once network access exists and their content is defined | They need outside services |
| Vertical position on a notch | Offset for the pill only | The notch cannot move |

## Permissions this would add

| Permission | Milestone |
| --- | --- |
| App group and browser extensions | 5 |
| Audio capture, optional, for the real visualizer | 5 |
| Write access to folders you choose, App Management | 7 |
| Outgoing network, Keychain | 9 |

I ask before each one.

## Risks

| Risk | Response |
| --- | --- |
| The steady window blocks clicks in the menu bar | Test first, second way is described |
| The new animation costs too much power | Measured after milestones 1 and 2, before building on it |
| The cleaner removes something you need | Trash only, allowed folders only, preview, confirmation, test folder first |
| Mole changes its output | Version check. Unknown output is shown as text, never interpreted |
| App Review refuses scripts for players or Mole | They can be left out of a store build |
| The size of this brief | One milestone at a time, and each is usable on its own |

## Decisions

1. **Now:** approve the order and milestone 1.
2. **Before milestone 5:** the paid Apple account.
3. **Before milestone 7:** how cleaning should work. I recommend keeping the sandbox, see `V03_ARCHITECTURE.md`. Milestones 1 to 6 do not depend on it.
4. **Before milestone 9:** network access, Google and Microsoft registrations.

## Milestone 1: result

Built on 23 December 2026, version 0.3.0 (3).

**Run:** 102 package tests on the MacBook Pro (macOS 27.3). The UI walk on a cloud Mac at `76feafd`, before the last small fixes. Release build with the same permissions as before.

**Closed in code and tests:** N1, N2, S1, S3, W4 to W9, P1, P2, U1, U2. P6 fell from 8 warnings to 0 in one launch. P7 did not appear in that launch, which proves little. S4 has its pin button, the rest follows in milestones 2 and 3. W1's cause is gone, because the window keeps its size.

**Measured on the MacBook Pro**

| | 0.3.0 | 0.2.0 |
| --- | --- | --- |
| Processor at rest | 0.0 to 0.4% | about 0.3% |
| Memory | 38 MB after 5 minutes, most likely unopened | 135 MB after 28 minutes of use |
| Memory after 60 openings, test build | 22 MB, the same as after 10 | not measured |

An idle open island draws nothing. The processor time of the opening animation on a real display is still unknown: the test window is outside every display and draws without a limit, so its numbers say nothing about real use.

**Seen by a person:** nothing yet. **Untested:** smoothness on the notch, real file drags, a real display change, sleep and wake, scripts to real players and Mail from the new queue, reopening the app with a hidden menu bar icon.

## Milestone 2: result

Built on 23 December 2026, version 0.3.0 (4).

**New:** one island shape with curves into the top edge, a morph between closed, notice and open, up to two activities beside the notch, a player with running progress, cards of two heights without gaps, two-finger swipes, and a short notice for each new song.

**Run:** 107 package tests on the MacBook Pro. The UI walk on a cloud Mac. Slowed-down pictures of opening and closing, with a simulated notch and a sample song: the body moves as one piece, and the cover flies between its two places.

**Seen by a person:** nothing yet. **Untested:** smoothness at full speed on the real notch, swipes with real fingers, real players, processor time while the island opens.

**Limits:** the moving bars show that something plays and do not measure sound. A new song appears up to 5 seconds late, because players are asked and do not tell. Where Home or a list scrolls, a swipe scrolls it, so swipe on the top strip there.

## Milestone 3: result

Built on 23 December 2026, version 0.3.0 (5).

**New:** six presets, up to twelve saved ones, and Custom, which keeps the own arrangement while a preset is in use. Width, height, corners, spacing, waiting times, speed, position and distance from the top. Three widths for each card. A line shows where a dragged feature lands. Each change shows in the real island for a moment. New installations start with Balanced, and an existing arrangement stays as it is.

**Run:** the package tests on the MacBook Pro, with every size and position on three displays. The UI walk applied a preset, went back to Custom and dragged a feature. Its last step, opening a menu, failed once without a known cause and is repeated with milestone 4.

**Seen by a person:** nothing yet. **Untested:** a floating island at the left and right edge of a real display, VoiceOver actions.

**Not in this milestone:** options for the Timer, Tray, Battery and Stay Awake cards. New modules arrive with their milestones.

## New look and milestone 4: result

Built on 23 December 2026, version 0.3.0 (9). The look came first, after the owner's picture of the wanted Home tab.

**New look:** a wide dark panel, tabs in a capsule, round buttons, and three even columns of cards. New System card with processor and memory. New cards for calendar, timer, battery, player, mail and apps. The content grows together with the island. The Balanced layout now also applies to everyone who has not arranged the island. New app icon.

**Player:** shows only what plays. A click opens the player or the tab. Found by the owner: without the browser's JavaScript setting the first YouTube tab was shown for good, playing or not.

**Milestone 4:** Dock icon on and off with a Dock menu, menus in the menu bar, options for File Tray, Timer, Battery and files, and the pages Storage and Privacy.

**Also fixed:** a preview of the island stayed open when the pointer had been on it.

**Run:** the package tests and a release build on the MacBook Pro. The UI walk on a cloud Mac at `9578386`, with pictures of every page.

**Seen by a person:** see the thread of the project. **Untested:** YouTube with real videos after the fix, smoothness on the real notch, the Dock switch on the owner's Mac.

**Limits:** weather needs internet access or a paid Apple account and is not in the app. A muted video does not count as playing.

## Milestone 6 and new wishes: result

Built on 23 December 2026, version 0.3.0 (11). The owner put the system monitor before milestone 5 and added wishes.

**System monitor:** processor, memory, network, disk, battery, heat and the busiest apps, on the card, beside the notch and in a window of its own, with four warnings. Its numbers matched top, vm_stat, netstat, iostat and ps on the MacBook Pro.

**New:** calendar by day, week and month. Notes, saved as they are typed. Mail and calendar straight from Gmail and Outlook after one sign-in. The Layout page draws the island, and every place takes a feature by drag or from a menu. A shorter Privacy page.

**YouTube, found by the owner:** after a pause the island went on playing, because Chrome keeps its sound open for 10 seconds (measured: 10.04 to 10.06). Chrome lets the display sleep within 0.04 seconds of a pause, so the app now follows that. The small text about the browser setting is now the button Allow Controls, and Show in Chrome closes the island first.

**Run:** 137 package tests and a release build on the MacBook Pro. The UI walk on a cloud Mac with pictures of every page. A sandboxed test app without a team could save, read and delete its own Keychain entry. After an update macOS asks before it may read the entry again.

**Seen by a person:** nothing yet in this version. **Untested:** signing in to Google and Microsoft, because the app is not registered with them yet, so the Connect buttons for them stay hidden. The pause and Allow Controls with a real YouTube page. Safari's delay after a pause.

**Limits:** only the main calendar of an online account. With Chrome's setting off, a pause made while Chrome is not in front shows after 10 seconds. No app can open Chrome's menu item without the Accessibility permission.

## Milestone 8: result

Built on 23 December 2026, version 0.3.0 (13).

**Calculator:** its own parser with precedence, functions, percent and degrees or radians. No text is ever run as code, and long or deeply nested text is refused. History, undo, copy, keyboard, in the island and in the window.

**Main window:** Calendar, Notes, Calculator and System Monitor with a sidebar. It can be resized. Opening the app again now leads here.

**Calendar:** day, week, month and agenda, search, choice of calendars, the next meeting with Join. Events in the calendars of this Mac can be added, changed and deleted, each after Save or a confirmation. A repeating event asks whether later ones change too.

**Notes:** folders, tags, search, Markdown with check boxes, and inserting the copied text. Text that an app marks as private is not inserted.

**Command search:** ⌃⌥K finds every page and action and the notes, and works out formulas.

**Also fixed, found in a check of the installed app:** a deleted clip or note could stay readable in the log file beside the database, and in the backup made by an update. Deleting now empties the log and removes the backup.

**Run:** 157 package tests and a release build on the MacBook Pro. Two UI walks on a cloud Mac. One of them allowed the calendar and added, changed, found and deleted a real event in the empty calendar of that machine. It is not in the repository, because on a personal Mac it would write to a real calendar.

**Seen by a person:** nothing yet. **Untested:** repeating events in a real calendar, calendars of iCloud, Google or Exchange accounts, VoiceOver, macOS before 27.

**Limits:** Google and Outlook events from a direct sign-in are read only. Events with guests are changed in the Calendar app, because macOS would write to the guests. The search covers one year back and one ahead. No new permission, entitlement or dependency.

## Milestone 10: result

Built on 23 December 2026, version 0.3.0 (14).

**Notifications page:** for each of nine kinds: open the island, stay beside the notch, or off, and with or without a sound. How long notices stay, whether they show names and titles, and quiet hours with an exception for meetings and timers. The switches that mail, music and the clipboard had before keep their value.

**No flood:** one notice at a time, important ones first. Several of one kind that nobody has seen yet become one, such as "9 new messages".

**New:** a focus timer with breaks (Pomodoro). Downloads from a folder the user picks, with progress for apps that report it to macOS. A notice of its own for screenshots, with Copy. Announcements of new mail by account.

**Limits:** updates of DynamicMac are not announced, because the app does not look for them on the internet. Cleanup progress comes with milestone 7. macOS does not tell the app when a Focus is on. Whether a meeting is in progress is known only from the calendar. No new permission, entitlement or dependency.

**Run:** the package tests and a release build on the MacBook Pro. A test there found that a new download had no name for the first half second, which is fixed.

**Seen by a person:** nothing yet. **Untested:** the click-through of the new pages, which waits for one combined run near the end. Real downloads in Safari and Chrome from inside the sandbox, notices on the real notch, and sounds.

## Milestone 11: result

Built on 23 December 2026, version 0.3.0 (15).

**Privacy:** the Privacy page and the policy cover downloads and screenshots. Text that was removed from a note while editing no longer stays in the log beside the database.

**Accessibility:** VoiceOver says when a notice appears, without its content. Reduce Motion, Reduce Transparency and Increase Contrast were followed before.

**Settings:** each feature page has its own Notification part. The focus timer and the categories are easier to find.

**Open:** the owner has not said what "Developer Tools" and "AI Usage" in the brief should do, so they are not built. A pass with VoiceOver by a person. The audit of XCUITest runs with the combined UI walk near the end.

**Run:** 169 package tests and a release build on the MacBook Pro. Opening and closing the island 120 times showed no steady growth in memory. At rest the app took about 0.35% of one core and 79 MB over 2 minutes.

**Seen by a person:** nothing yet. **Untested:** the new pages by hand, light mode, VoiceOver, hours of use.

## Milestone 5: result

Built on 23 December 2026, version 0.3.0 (16). An extension for Chrome in place of the setting for Apple events. Safari waits for a paid developer account.

**Works:** title, artist, position, play, pause, skip, seek, a picture and Show, on YouTube and YouTube Music. News arrives at once instead of every few seconds. Settings has three steps, because no app may install an extension by itself.

**Run:** the extension in Chromium on Linux with stand-in pages. The package tests. On the MacBook Pro, the helper of the installed app: it takes about 3 MB, shows no window and ends with Chrome or the app.

**Seen by a person:** nothing yet. **Untested:** the real extension in the owner's Chrome, the real YouTube pages and the save panel. Those need the owner's clicks.

## Milestone 7: result

Built on 23 December 2026, version 0.3.0 (18). The owner chose a cleaner of our own that only moves files to the Trash.

**Works:** app caches, old logs, old downloads and large files, each in a folder the user allows. A scan, a list with every item, selection, a confirmation, the move, a result with what was left in place, and a log without names. A scan and a clean can be cancelled.

**Left out:** Mole, an uninstaller, leftovers of removed apps and system optimization. They need access that the sandbox does not give, or guesses about which files belong to an app.

**Run:** package tests in a temporary folder with a stand-in for the Trash: links, changed files, open apps, forbidden places, cancelling. On the MacBook Pro, a sandboxed test app moved a file and a folder to the real Trash.

**Seen by a person:** nothing yet. **Untested:** a real clean with folders allowed in the open panel, and access to them after a restart.

## Milestone 12: state

Started on 23 December 2026, version 0.3.0 (20). Not finished.

**Memory:** the island, the settings and the main window opened many times in a test on the MacBook Pro: the first opening costs memory that macOS keeps, later ones add nothing. Drawn clipboard pictures now share 24 MB. Build 18 once reached 182 MB, with a peak of 280 MB, after 37 minutes of use. The cause is not found.

| Installed app on the MacBook Pro | Processor, of one core | Memory |
| --- | --- | --- |
| Build 18 at rest | 0.24% | 82 MB |
| Build 20, 32 minutes, sound in Chrome without the extension, windows hardly used | 2.5% | 80 MB, peak 85 MB |

**Run:** the UI walk of all pages on a cloud Mac with build 19 passed. All 182 package tests pass on the MacBook Pro with build 20, `onlyTheVisibleIslandTakesClicks` in a run of its own: it failed while the settings window was not on the visible desktop, and passed there and on a cloud Mac. A click-through on a cloud Mac with the code of build 20 passed too: the cleaner moved a large file to the Trash after its question and left the small one, quiet hours turn on, the example notice shows, a download reports 40% beside the notch and then its arrival, and the focus timer starts.

**Not measured:** build 20 in silence, music playback with the extension, several activities, the open island, the open system monitor, hours of use.

**Accessibility audit:** on the Notifications page, Apple's audit reports some text over the glass background as low in contrast, and the pop-up buttons as without an action. The pictures show dark text on a light background. A person should judge both with VoiceOver.

**Untested:** a clean of real caches and downloads, downloads by real browsers, a notice held back during quiet hours by click, and VoiceOver.
