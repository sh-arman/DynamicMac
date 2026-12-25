# Code cleanup plan

A name-by-name search of all sources, followed by a look at each match. Nothing is removed only because a search did not find it. The tests run after each step.

## Remove

| What | Why it is safe |
| --- | --- |
| The Chrome extension: `ChromeLink`, `ChromeHelper`, `ChromeExtension/`, `LocalServer`, the start as Chrome's helper in `DynamicMacApp`, 5 tests | The steps to set it up were removed on 23 December at Arman's wish, so no new user can reach it. YouTube works without it, through Chrome's own option. It also takes away a local socket and a second way to start the app |
| `ClipStore.setKind`, `CalendarDroplet.openSource`, `CalendarDroplet.checkAgain`, `NotesService.canInsertCopy` | No use anywhere in the app |

## Keep, although a search calls it unused

Methods that macOS or SwiftUI calls: `validateDrop`, `draggingEntered`, `canBecomeMain`, `makeBody`, `presentationAnchor` and similar. `Measurement.swift` is not part of a normal build and is needed for every comparison.

The code for Outlook sign-in stays. It is tested with made-up answers, hidden while the client ID is missing, and needs only that ID.

## Documents

- Plans and audits of 0.2 to 0.4 move to `docs/history`, so that they are not mistaken for the present state.
- `IMPLEMENTATION_PLAN.md` moves there too. Its targets are now in `TESTING.md`.
- `docs/v04/DYNAMICMAC_LIMITS.md` becomes `docs/LIMITS.md`.
- New: `CONTRIBUTING.md`, `SECURITY.md`, `CHANGELOG.md`, `RELEASE_NOTES.md`.

## Not planned

A rewrite, a new structure or a change to the database. Nothing found asks for it.
