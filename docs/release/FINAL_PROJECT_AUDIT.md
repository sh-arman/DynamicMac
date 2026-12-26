# Final project audit

The state before the first release. The current one is in [FINAL_RELEASE_REPORT.md](FINAL_RELEASE_REPORT.md).

25 December 2026, commit 7790d98 (after build 30). By reading the code, the history and the measurements so far. What was only read and not run says so.

## The project

| | |
| --- | --- |
| Code | 22,300 lines of Swift in 13 modules, plus a thin app target |
| Dependencies | One: GRDB 7.12.0, MIT, pinned to an exact version |
| Tests | 202 package tests, 4 UI walks |
| Oldest macOS | 14. Checked on 27.3, and by start only on 15.8 and 26.7 |
| Rights | Sandbox, internet as a client, files the user picks, calendars, Apple Events to Music, Spotify, Safari, Chrome and Mail |
| Repository | Private, one branch, no tag, no release, 15 MB with its history |
| History | 162 commits, all by the author "Claude" |

## What is sound

- **One owner for each thing.** `AppContainer` creates every service. Clips, notes and files each have one store that writes. There is one window, and one island for each display.
- **The boundaries hold.** `CoreKit`, `PlatformKit` and `PersistenceKit` know nothing of the interface. No module imports one above it.
- **Safety.** Copies marked as private are not read. Sign-in keys are in the Keychain only. Requests go to a fixed list of servers, without cookies or redirects. The cleaner checks each file again before it moves it, and only to the Trash. No scripts from user input, no private API, no `@unchecked Sendable`. One `nonisolated(unsafe)`, in `KeyCatcher`, for an event that never leaves the main thread.
- **Secrets.** A search of all 162 commits found no key, password, certificate or home folder path. The only matches are made-up examples in a test. The Google client ID is public by design.
- **No leftovers** such as TODO, debug prints or commented-out code. The measuring code is compiled only with `-DMEASURE`.

## What needs work

| Area | Finding | Where |
| --- | --- | --- |
| Performance | Opening and closing the island costs 27% of a core and 44% in WindowServer while it moves | `docs/performance` |
| Performance | About 6 to 8% of a core while media plays. The cause is redrawing, being measured | `docs/performance` |
| Bugs | Five small ones found by reading | `BUG_REPORT.md` |
| Unused parts | The Chrome extension with its local socket. Nobody can set it up since version 0.3 (24) | `CODE_CLEANUP_PLAN.md` |
| Documents | Five generations of plans side by side. No contributing, security or change notes | `CODE_CLEANUP_PLAN.md` |
| Release | No DMG, no notarization, private repository | `RELEASE_READINESS_PLAN.md` |

## Limits that no fix here can change

- Without a paid Apple account the app cannot be notarized. macOS warns once, and the user has to press Open Anyway.
- Gmail sign-in is not verified by Google, so it allows at most 100 people and shows a warning.
- Outlook has no direct sign-in. It works through the accounts of macOS.
- The full list is in `docs/LIMITS.md`.

## Not checked by anyone yet

macOS 14, Intel, two displays, a full-screen video, 8 hours without a break, VoiceOver, battery life.
