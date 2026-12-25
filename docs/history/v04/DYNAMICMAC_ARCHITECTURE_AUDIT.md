# DynamicMac: architecture audit

23 December 2026, build 20, commit `0f5fce3`. No code was changed for this audit. "Read" means found in the code, "measured" means run on a Mac, "guess" is marked as one.

## Shape of the app

| Part | Where | State |
| --- | --- | --- |
| Entry point | `App/DynamicMacApp.swift`. `Main` first handles Chrome's helper, then starts a SwiftUI app whose only scene is the menu bar icon | Good |
| Composition root | `AppShell/AppContainer.swift`. The only place that makes services | Good: one owner for each service |
| Services | One object each for clipboard, tray, notes, system, music, mail, calendar, cleaner | Good: no module makes a second one |
| Main window | `AppShell/MainView.swift`, five places | Too small: misses Mail, Music, Clipboard, File Tray, Dashboard and Settings |
| Settings | `AppShell/SettingsView.swift`, 22 pages in its own window | **The cause of the second window** |
| Island | `IslandKit`, one panel for each display | Stays |

There is no `WindowGroup` and no `NavigationStack`. All windows come from AppKit code, so the fix is in few places. Dependencies: only GRDB.

## Every window

| Window | Made in | When | Plan |
| --- | --- | --- | --- |
| "DynamicMac" | `WindowPresenter`, `openMain` | Main window | **The only window** |
| "Settings" | `WindowPresenter`, `openSettings` | Gear, menu, Options…, start | Becomes a page of the main window |
| "Welcome" | `WindowPresenter`, `showOnboarding` | First start | Becomes the first page of the main window |
| "Command Search" | `KeyPanel` in `CommandPalette` | Shortcut, sidebar | Becomes a layer over the main window |
| "Clipboard History" | `KeyPanel` in `HistoryPanel` | Shift-Command-V | Full history becomes a page. The shortcut opens the Clipboard page of the island, because it must paste into the app in front |
| File preview | `NSPanel` in `PreviewPanel` | Space on a file in the tray | Becomes a layer inside the island or the window |
| Island | `IslandPanel` | Always | Stays, as the brief asks |
| Selection for text from the screen | `SelectionWindow` in `CaptureKit` | While an area is chosen | Stays: it has to cover the screen, and goes away after one use |
| Open and save panels, sign-in page, "already running" | macOS | On demand | Stay: they belong to the system |

## Issues

### A1. System Monitor opens a second window

- **Root cause:** settings and features live in two windows with two sidebars. The page Settings › System Monitor holds only options, and its button "Open System Monitor" calls `openMain(.system)`, which shows the other window. The Cleaner page does the same.
- **Files:** `SettingsView.swift`, `MainView.swift`, `AppContainer.openMain`, `openSettings`, `WindowPresenter.swift`.
- **Now:** a click on a module leads to a second window with nearly the same sidebar.
- **Expected:** the sidebar stays, and only the content changes.
- **Fix:** one typed route (`Route`: a module, or a settings page) in one `Navigation` object. `openMain` and `openSettings` only set it. `WindowPresenter` loses its dictionary of windows and holds one.
- **Performance:** one window less to draw. Its glass and its open page also stop working behind the other one.
- **Test:** a UI test that opens every module and every settings page, by sidebar, island, menu, shortcut and command search, and checks after each that the app has one ordinary window.

### A2. Modules without a page in the main window

- **Root cause:** Mail, Music, Clipboard, File Tray and an overview exist only as island cards or panels.
- **Files:** `MainView.Place`, `MailViews.swift`, `MusicDroplet.swift`, `HistoryView.swift`, `TrayDroplet.swift`.
- **Now:** Clipboard opens a floating panel. Mail and Music lead to settings.
- **Expected:** each has a page in the central area.
- **Fix:** pages that show the state of the existing services. No new services.
- **Performance:** a page works only while it is visible.
- **Test:** the same UI test, and a test that a service exists once.

### A3. Options are far from the module

- **Root cause:** "Options…" opens the settings window.
- **Expected:** the options open beside the module, in the optional panel on the right.
- **Files:** `MainView.swift`, `SettingsView.content`.
- **Fix:** the same option views, shown in the panel. They also stay reachable under Settings.
- **Performance:** none. **Test:** UI test and pictures.

### A4. Large files

- **Root cause:** `ConnectionOptions.swift` (683 lines), `MusicDroplet.swift` (685) and `OnlineClient.swift` (563) hold several subjects.
- **Fix:** split where a milestone touches them: Gmail, Microsoft and sign-in apart, players and views apart. No split for its own sake.
- **Now and expected:** works, but is slow to change safely.
- **Performance:** none. **Test:** the existing 182 tests must pass unchanged.

## Names from the brief

| Brief | Today | Plan |
| --- | --- | --- |
| `AppShell` | The package target has this name | The root view of the one window |
| `SidebarNavigation` | Two sidebars with a shared `SidebarRow` | One view |
| `MainContentContainer`, `ModuleRouter` | `MainView.content`, `SettingsView.content` | One router for the typed route |
| `AppHeader` | A title in each window | One header |
| `SettingsContainer` | `SettingsView` | The same pages, inside the main window |

## Permissions and entitlements today

App Sandbox, files the user picks (read and write), saved access to them, internet as a client, calendars, and Apple events to Music, Spotify, Safari, Chrome and Mail. The one-window work and the heat work need no new one.
