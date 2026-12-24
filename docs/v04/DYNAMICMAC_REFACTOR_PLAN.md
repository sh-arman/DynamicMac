# DynamicMac: refactor plan

23 December 2026. This plan needs the owner's approval before any large change. It keeps every service, the database, the design system and the island, and replaces how windows and pages are put together. No new dependency.

## Rules for every milestone

1. Change, then all package tests, format check and release build.
2. Install **once** at the end of the milestone. Each install makes macOS work hard for minutes (Performance P9).
3. Measure the same scenes as in the baseline.
4. Tell the owner what was tested, what a person saw and what is open. Then the next milestone.

## Order

| # | Milestone | Solves | Done when |
| --- | --- | --- | --- |
| **1** | **One window** | A1, A2 (frame), A3 | Every module and every settings page opens inside the one window, by sidebar, island, menu, shortcut and command search. A UI test finds one ordinary window after each. Nothing that worked is lost |
| 2 | Heat | P1 to P8, P10 | First the missing scenes: video in Chrome and the pinned island, with and without the app. Then the fixes, measured before and after. With the island closed and nothing playing, the app stays below 1% of a core. Hidden pages do no work |
| 3 | System Monitor page | Brief, phase 7 | One service, readings at the rates below, nothing running unseen. No invented graphics load or temperature |
| 4 | Mail: connection center and Gmail | I1 | Three providers with their true state. The owner signs in with a real Gmail account, signs out, and signs in again |
| 5 | Mail: Outlook, Apple Mail, inbox page | I1, I2 | Inbox page with filters, search and recent mail. Outlook only after a real sign-in. Without a Microsoft ID it says "Not ready in this version" |
| 6 | Calendar | Brief, phase 5 | Repeat rule, alarms and time zone when creating. No event twice across Apple, Google and Outlook. Guests are shown, not invited, as EventKit cannot add them |
| 7 | YouTube and media | I4 | One guided setup. In the owner's Chrome: title, channel, picture, pause, skip, seek. No picture frame and no button that does nothing |
| 8 | Island, settings center, look | Phases 8 and 9 | Low-power mode, readable text over glass, settings in the brief's 13 groups |
| 9 | Full test and limits | Phases 10 to 12 | All scenes of the baseline again, 30 minutes of use, list of what macOS does not allow |

Two causes of heat are small and safe. They go into milestone 1, because the pages are touched there anyway: the double loops (P2) and Mail asked every 3 seconds (P3).

## Milestone 1 in detail

| Step | Change | Files |
| --- | --- | --- |
| 1 | `Route`: a module, or a settings page. `Navigation` holds the current one | New `AppShell/Navigation.swift` |
| 2 | One window: sidebar, header, content, optional panel with the module's options | `MainView.swift`, `SettingsView.swift` |
| 3 | Settings and Welcome become pages | `SettingsView.swift`, `WindowPresenter.swift`, `AppContainer.swift` |
| 4 | Pages for Dashboard, Clipboard, File Tray, Music and Mail, from the services that exist | `MainView.swift`, the modules |
| 5 | Command Search and the file preview become layers | `CommandPalette.swift`, `PreviewPanel.swift` |
| 6 | Shift-Command-V opens the Clipboard page of the island and still pastes into the app in front | `HistoryPanel.swift`, `IslandKit` |
| 7 | UI test for one window, unit tests for every route | `UITests`, `AppShellTests` |

**What stays outside the window:** the island, the area selection for text on the screen, and what belongs to macOS (open panels, permission questions, sign-in).

**Risks:** the Clipboard shortcut must not take the focus from the app in front. If a test shows that the island cannot do this, the present panel stays for the shortcut only, and the owner is told. Keyboard use of the sidebar is checked by the UI test.

**Way back:** each step is one commit. The build before stays in the repository.

## How often things are read

| Reading | Today | Plan |
| --- | --- | --- |
| Processor, memory, network | 3 s, also when not visible | 3 s, only while visible |
| Disk use, battery | With the others | 10 s and 30 s, battery also on its event |
| Media | 2 s, 4 s in the background | On events with the extension. Otherwise 2 s while visible |
| Mail in the Mail app | 3 s while the card shows | 30 s, and at once when Mail comes to the front or is left |
| Gmail and Outlook | Chosen by the user | The same, at least 1 minute |
| Calendar | On its event, clock every 30 s | The same |
| Low-power mode | Does not exist | Half as often, no moving bars, no blur |

## What is needed from the owner

| When | What |
| --- | --- |
| Now | Approval of this plan and of milestone 1 |
| Milestone 4 | Gmail and Calendar APIs on, own address as test user, one real sign-in |
| Milestone 5 | A Microsoft client ID, or the decision to leave Outlook out for now |
| Milestone 7 | Once: turn on Developer mode in Chrome and drag the folder. Or later the Chrome Web Store, for a one-time fee |

New permissions: none for milestones 1 to 5. Writing events straight to Google or Outlook would need a wider permission there and is asked for separately. Events can be written today through the calendars on the Mac.

## Results, 24 December 2026

**Run:** 196 package tests on the MacBook Pro (macOS 27.3), a Release build, and a click-through of every page on a cloud Mac with sample data (macOS 27.0.1): welcome, island, clipboard, notes, calculator, all main pages, both connect menus, command search, all 23 settings pages, a drag in the layout, downloads, notices, and a real clean into the Trash. All four walks passed at c9ac9f7.

**Seen by the owner:** YouTube in Chrome with Chrome's own option turned on.

**Not tested:** a real Gmail or Google Calendar sign-in, a real Apple Mail account in the new page, YouTube in Safari with controls, Spotify, macOS 14 and 15 with this version, Intel Macs, and the heat of a playing video with and without the app.

**Not available:** direct Outlook sign-in. It needs a Microsoft app registration first.
