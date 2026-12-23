# Architecture

One process: an Xcode app target plus the local package `Packages/DynamicMacKit`. AppKit owns windows, focus and drag and drop. SwiftUI draws inside them.

## Modules

A module imports only modules below it.

| Module | Responsibility |
| --- | --- |
| `App` | Entry point only |
| `AppShell` | Composition root, menu, shortcuts, and the one window with every page: features, settings, welcome screen, command search |
| `CaptureKit` | Text recognition, screenshot folder, copying text from the screen |
| `ClipboardKit` | Watching, privacy filter, history page, clipboard tab |
| `TrayKit` | Drag in and out, previews, tray tab |
| `NotesKit` | Notes in the tab and the window, Markdown, saving as the user types |
| `CalculatorKit` | Formula parser, calculator in the tab and the window |
| `CleanKit` | Finding old and large files in allowed folders, the preview, moving to the Trash |
| `BuiltInDroplets` | Timer, downloads, calendar and meetings, mail, now playing, apps, battery, stay awake |
| `IslandKit` | Panel, notch geometry, states, displays |
| `DropletKit` | Contract between a module and the island |
| `PersistenceKit` | SQLite, migrations, search, content files |
| `PlatformKit` | Wrappers around system services that tests replace |
| `DesignSystem` | Tokens, appearance settings, surfaces, shared controls |
| `CoreKit` | Logging, the user-facing error contract, the settings store |

A Droplet is a page with its own tab, a card on the Home tab, or a round button at the top of the island. It does no work before `start` or after `stop`. A card without `hasContent` leaves Home until it has something to show, as the player does while nothing plays. To add one, conform to `Droplet` and register it in `AppContainer`.

## Rules

- **Dependency injection:** initializers only. `AppContainer` is the one place that creates services. Use a protocol where a test must replace the system, not everywhere.
- **Errors:** each module has a typed error. Errors shown to people conform to `UserFacingError` and say how to recover. A denied permission is a state, not an error.
- **Logging:** `Log` has one category per module. Content is never logged. Unknown error text is marked private.
- **Settings:** one `Preferences` struct per feature, kept by `PreferenceStore`. Its coding keys are the names in the user defaults, so never rename them.
- **Style:** views take sizes, fonts and motion from `Tokens.swift`, and round corners through `rounded`, `cardSurface` or `Look.radius`, so the user's appearance reaches all of them.
- **State:** `@Observable` models on the main actor. The database is the only copy of stored data.

## Concurrency

- Swift 6 mode, warnings as errors.
- Modules with an interface default to the main actor. `CoreKit`, `PersistenceKit` and `PlatformKit` do not.
- Pasteboard access stays on the main actor in short reads. Hashing, thumbnails, OCR and database work run off it.
- Only `Sendable` values cross actors. `NSPasteboardItem`, `NSImage` and `NSScreen` never do.
- Every long-running task has an owner that cancels it.

## Persistence

GRDB 7 on SQLite, in the sandbox container at `Application Support/DynamicMac`, with folder mode 0700.

- `AppDatabase.open` refuses a file written by a newer version, backs up existing data before a pending migration, then migrates. A failed migration leaves the data unchanged.
- `Schema.swift` holds append-only migrations. 
- Search uses FTS5 with the trigram tokenizer, kept in step by triggers.
- Content up to 64 KB is stored in the row. Larger content is a private file named by its SHA-256, written before its row.
- Deleting overwrites the old bytes (`secure_delete`), empties the write-ahead log, which could still hold them, and removes the backup. Erasing everything also compacts the file.
- Copied and dropped files are stored as read-only bookmarks. The app never copies, moves or changes them. Only the cleaner has bookmarks that allow writing, one for each folder the user allowed.
- The file is not encrypted by the app. It relies on the sandbox, FileVault and the privacy filter.

## A copy, step by step

1. `ClipboardService` sees a new change count. An ignored app in front, now or at the last check, ends it here.
2. `PasteboardReader` looks at the types first. A private marker ends it before any content is read.
3. `ClipBuilder` runs off the main thread: secret patterns, kind, hash, thumbnail.
4. `ClipStore` saves it, or moves the clip with the same hash to the top.
5. The service reloads what the island shows and raises `revision`. Views load again from the store.
6. After the app writes to the pasteboard itself, it remembers the change count, so it never records its own copy.

## The main window

- **There is only one.** `WindowPresenter` owns it. `Navigation` holds the `Route`: a place, a settings page or the welcome screen. A feature that wants to be seen calls `AppContainer.openMain` or `openSettings`, and never makes a window. Only macOS adds its own: permission questions, open panels and the sign-in page.
- **A page does no work that nobody sees.** Closing the window drops its content. While it is in the Dock or fully covered, everything started with `whileVisible` stops. Use that instead of `task` for anything that looks again and again.
- **Low-power mode** reaches every feature through `Droplet.setSaving`, and every surface through `Look`.

## The island window

- **One window for each display, and it never changes size.** It has room for the largest island. macOS sends a click to whatever is below where nothing is drawn, so the empty part does not block the menu bar. Never set `ignoresMouseEvents` on it: that turns this off for good. A display change moves the window and keeps the island open.
- **`IslandMachine` decides.** Its states are idle, active, hovering, expanding, expanded, pinned, dragging and collapsing. Events go in, and size, page and timers follow. `IslandController.change` is the only place that applies a result, with at most one animation.
- **`NoticeCenter` shows one notice at a time.** More important ones go first, the others wait until they were shown or have expired. Urgent notices, such as a finished timer or a meeting, also appear in an open island. Nothing is shown while the display sleeps. `NoticeSettings` decides for each `NoticeKind` whether it opens the island, stays beside the notch or is off, and whether it has a sound. Several waiting notices of one kind become one. A notice without a kind answers something the user just did and always appears.
- **One body, three contents.** `IslandShape` draws the island, and its size, corners and top curves animate together. The closed, notice and open contents share one place and fade inside it. The cover of what plays moves between them.
- **The layout is data.** `IslandPreset` holds the size, the spacing and the features. The settings and `DropletRegistry` hold what is in use, and a preset only writes to them. `IslandMetrics` limits every saved number before it reaches the window.
- **Activities.** Each Droplet may have a `CompactStatus` with an importance. The closed island shows the first two, and a sideways swipe changes which one is in front.
- **The moving bars are decoration.** They show that something plays and do not measure sound. Core Animation runs them outside the app.
- It is a non-activating panel at the status bar level, so it does not take focus.

Scripts for other apps run in `ScriptRunner`, one after another on a queue of their own. `NSAppleScript` may only be used on the main thread, so this uses OSAKit, whose AppleScript component reports that it is thread-safe.

## Pictures of videos

`VideoPicture` asks `i.ytimg.com` for one small picture for each new video. It sends the ID of the video, no cookies and no account, follows no redirect and can be turned off.

## Chrome's extension

**Not offered in the app any more.** Setting it up took steps that ordinary users should not have to take. The code stays for a version in the Chrome Web Store, and runs only on a Mac where it was set up before.

- `ChromeExtension` holds the extension, written for this app. It runs on `www.youtube.com` and `music.youtube.com`, never in incognito windows, and asks for no other page and no network.
- Chrome's native messaging starts the app's own executable with the address of the extension as its argument. `ChromeLink.helpIfAsked` sees that before AppKit starts, and `LocalServer.relay` then only passes bytes between Chrome and a socket file in the app's container. The helper ends with Chrome, with the last YouTube page or with the app.
- `ChromeLink` treats what arrives as untrusted: the size of a message, the texts, numbers and the number of pages are limited, the other side must be the same user, and only six fixed commands ever go back.
- Chrome learns about the helper from a file in its own folder. The sandbox allows writing it only through the save panel, which is why the app has the entitlement to write to files the user selects. The file names the place of the app, so Settings asks again after the app was moved.
- The key in `manifest.json` is public and gives the extension the same ID on every Mac. Nothing is signed with it.
- While the extension is connected, Chrome gets no Apple events.
- Loading the extension also serves YouTube pages that are open already. Its first message carries its version, and the app asks an older one to load its files again. Settings calls it set up only after such a message, and connected only while it is.

## The cleaner

- `CleanScan` looks only inside the folder the user allowed for a kind. Caches and logs have one fixed place. For the other kinds, `isAllowed` refuses the Library, hidden folders and everything outside the home folder and other disks.
- It never follows a link and leaves out iCloud files, packages, the caches of macOS and those of open apps.
- Nothing moves without the user's selection and a confirmation. Right before each move it checks that the item is still inside the folder with links resolved, that it is the same file with the same date, and that its app is still closed.
- `FileManager.trashItem` is the only call that changes anything. There is no code that deletes a user's file.
- The log keeps dates, counts and sizes, no names. There is no Mole, no administrator access and no system optimization, because the sandbox rightly allows none of it.

## Mail and online accounts

- `MailDroplet` keeps one `Inbox` per source: the Mail app, through its scripting interface, and each Gmail or Outlook account. The card shows one source or all of them, and a message with the same Message-ID counts once.
- `OnlineAccounts` holds the Gmail and Outlook accounts, and `MailDroplet` and `CalendarDroplet` share it, so one sign-in serves both. Each can leave an account out. Two requests at the same time share one renewal of a pass.
- `CalendarDroplet` keeps the events of each account for the next 7 days and for the week or month on the card, and asks again after 5 minutes. An event with the same title and start on this Mac and online counts once.
- `OnlineClient` makes every request the app ever sends. It refuses servers that are not on its list, follows no redirect and keeps no cookies or cache.
- Signing in uses `ASWebAuthenticationSession` with PKCE. There is no client secret. The client IDs in `OnlineProvider` are public by design, and a provider without one is not offered.
- The scopes are the smallest that show senders, subjects and events: `gmail.metadata` and `calendar.events.owned.readonly`, `Mail.ReadBasic` and `Calendars.ReadBasic`. None gives the text of a message or can change anything. Only the main calendar of an account is read, because listing the others needs one more permission.
- Only the lasting key is stored, in the login Keychain. With ad-hoc signing macOS sees each new version as another app, so it asks once per update whether DynamicMac may read the key.

## Platform limits

- The pasteboard has no change notification, so history needs polling.
- macOS 15.4 and later can ask or deny when an app reads the pasteboard in the background.
- macOS 27.3 has its own Live Activities in the menu bar. The app's window can sit beside them but cannot join them.
- There is no public API for Now Playing across apps, the system volume display or the lock screen. Music, Spotify, Safari, Chrome and Mail are reached through their own scripting interfaces, with fixed scripts in `BuiltInDroplets`.
- YouTube's buttons are found by their class names, which YouTube can change. Play, pause and seek use standard web APIs.
- Without the extension or the browser's JavaScript setting only the titles of YouTube tabs are known. `SoundOutput` asks Core Audio whether the browser puts out sound, and the tab is then a judgement: the one just opened, or the one that played before. A muted video does not count as playing. Safari's sound comes from a WebKit process that other apps use too.
- The System card uses public Mach calls. There is no public API for the graphics processor or temperatures, so the card does not show them.
- App Store: Apple rarely approves the `temporary-exception.apple-events` entitlement those interfaces need. `Automation.permittedApps` reads the entitlement at runtime, so a build without it hides now playing and mail, and everything else works.
- WeatherKit needs a paid developer account, which would stop anyone from building the app from source, so there is no weather Droplet.
- macOS does not announce new screenshots, so the user picks the folder to watch.
- The progress of a download comes from `Progress.addSubscriber(forFileURL:)`, for apps that publish it. Files that only appear are found by `FolderWatch`.
- An app without a special entitlement cannot ask whether a Focus is on, so quiet hours are times in the settings.
