# Architecture

One process: an Xcode app target plus the local package `Packages/DynamicMacKit`. AppKit owns windows, focus and drag and drop. SwiftUI draws inside them.

## Modules

A module imports only modules below it. Features never import each other.

| Module | Responsibility | Exists |
| --- | --- | --- |
| `App` | Entry point and scenes only | Yes |
| `AppShell` | Composition root, settings, menu bar content | Yes |
| `IslandKit` | Panel, notch geometry, states, presentation queue | Milestone 2 |
| `ClipboardKit` | Monitor, privacy filter, history, actions | Milestone 3 |
| `TrayKit` | Drag in and out, bookmarks | Milestone 5 |
| `CaptureKit` | OCR, screenshot folder | Milestone 6 |
| `BuiltInDroplets` | Timer, calendar, weather, music | Milestone 7 |
| `DropletKit` | Contract between a module and the island | Milestone 2 |
| `PersistenceKit` | SQLite, migrations, search | Yes |
| `PlatformKit` | Wrappers around system services that tests replace | Yes |
| `DesignSystem` | Spacing, surfaces, shared components | Yes |
| `CoreKit` | Logging and the user-facing error contract | Yes |

## Rules

- **Dependency injection:** initializers only. `AppContainer` is the one place that creates services. Use a protocol where a test must replace the system, not everywhere.
- **Errors:** each module has a typed error. Errors shown to people conform to `UserFacingError` and say how to recover. A denied permission is a state, not an error.
- **Logging:** `Log` has one category per module. Content is never logged. Unknown error text is marked private.
- **State:** `@Observable` models on the main actor. The database is the only copy of stored data.

## Concurrency

- Swift 6 mode, warnings as errors.
- `App`, `AppShell` and `DesignSystem` default to the main actor. Other modules do not.
- Pasteboard access stays on the main actor in short reads. Hashing, thumbnails, OCR and database work run off it.
- Only `Sendable` values cross actors. `NSPasteboardItem`, `NSImage` and `NSScreen` never do.
- Every long-running task has an owner that cancels it.

## Persistence

GRDB 7 on SQLite, in the sandbox container at `Application Support/DynamicMac`, with folder mode 0700.

- `AppDatabase.open` refuses a file written by a newer version, backs up existing data before a pending migration, then migrates. A failed migration leaves the data unchanged.
- `Schema.swift` holds append-only migrations. Tables for later milestones arrive with those milestones.
- Search uses FTS5 with the trigram tokenizer, kept in step by triggers.
- Content under 64 KB will be stored in the row. Larger content will be a file named by its SHA-256 (Milestone 3).
- The file is not encrypted by the app. It relies on the sandbox, FileVault and the privacy filter.

## Clipboard to island (Milestone 4)

1. The monitor sees a new change count and passes types to the privacy filter before reading content.
2. The store saves the clip, then sends an event with its ID, type and title.
3. The island coordinator decides whether to show a card. Rapid copies replace the current card.
4. The island loads the preview by ID and never keeps the full content.
5. Buttons call the same actions as the history window. The app's own writes carry a private marker, so they are not captured again.

## Platform limits

- The pasteboard has no change notification, so history needs polling.
- macOS 15.4 and later can ask or deny when an app reads the pasteboard in the background.
- macOS 27.3 has its own Live Activities in the menu bar. The app's window can sit beside them but cannot join them.
- There is no public API for Now Playing from other apps, the system volume display or the lock screen. These are out of scope.
