# Current state audit

Audited on 23 December 2026: version 0.2.0, commit `570d98d`. The brief describes 0.1 with 67 tests. Version 0.2 has 74, and already covers part of the brief.

## How to read the status

| Status | Meaning |
| --- | --- |
| Works | Real implementation. The Evidence column says how it was checked |
| Partial | Real implementation that covers only part of the request |
| Built, not proven | Real implementation, but nobody has run it with a real account, app or permission |
| Missing | No code |
| Blocked | macOS or a service does not allow it |

Nothing in the app is mocked or UI-only. There are no fake success states.

## Feature matrix

Difficulty: S is hours, M is about a milestone step, L needs its own milestone.

| Feature | Current status | Problems | Required changes | Difficulty | Tests required | Evidence |
| --- | --- | --- | --- | --- | --- | --- |
| Light, dark, follow the Mac | Works | None known | Keep | S | Switching and persistence | Persistence test, screenshots of light and dark |
| Backgrounds, accent color, tint strength | Partial | No custom mode, border, shadow, corner, animation or separate island background | Appearance model with a Custom mode | M | Every value persists and resets | Persistence test, screenshots |
| Reduce Transparency and Reduce Motion | Built, not proven | Never viewed with the settings on | Check by hand | S | Manual | Code only |
| Design tokens | Partial | Spacing, two radii and motion exist. Type, shadows and rows do not. About 100 sizes and opacities are written inside views | Complete tokens, move views to them | M | Compile and screenshots | Code count |
| Settings window | Partial | 10 pages. No per-integration pages, reset, updates or start options | Rework navigation and pages | L | Every page opens, every setting persists | UI walk |
| Open at login | Built, not proven | Needs a logout to prove | Check by hand | S | Fake service tests exist | Unit tests |
| Global shortcuts | Works | Real presses on a real Mac not recorded | Check by hand | S | Exist | Unit test, registration works in the sandbox |
| Island: notch, floating, off, per display | Works | Size, position and collapse delay are fixed | Settings and layout inputs | M | Layout tests for each size | Layout tests, runs on the MacBook Pro |
| Island: hover, click, hold open, full screen | Works | Hover delay and click behavior are fixed | Settings | S | State machine tests | State machine tests |
| Drag features in, out and around | Works | Only a name and icon, no preview or per-module settings. No restore button | Module library with previews and configuration | M | Move, add, remove, restore | Unit test and a real mouse drag in the UI walk |
| Clipboard history, search, pins, favorites, categories | Works | No limit on total size, no content-type filter for saving | Two settings and a purge rule | S | Purge by size, skipped kinds | 21 tests, UI walk, search under 25 ms over 10,000 clips |
| Clipboard privacy: private markers, ignored apps, secrets, pause | Works | An ordinary password copied as plain text is saved | Explain it, no code fix exists | – | Exist | Unit tests |
| Paste right away | Built, not proven | Needs Accessibility and a real target app | Check by hand | S | Manual | Fake key poster tests |
| Text in images, copy text from screen, screenshot folder | Built, not proven | Screen Recording prompt never exercised | Check by hand | S | Exist | Text recognition runs in tests |
| File tray | Works | Real drags from Finder not recorded | Check by hand | S | Exist | 10 tests |
| Timer, battery, stay awake, apps | Works | No settings of their own | Per-module configuration | S | Exist | Unit tests |
| Now Playing: Music, Spotify desktop | Built, not proven | Spotify cover missing. Spotify is not installed on the test Mac. The Spotify scripts were never compiled against its dictionary | Real test, cover, source priority | M | Source selection | Music scripts compile on the Mac |
| Now Playing: YouTube, YouTube Music in Chrome and Safari | Built, not proven | Needs a developer setting in each browser. Depends on YouTube's class names for skip. Safari private windows cannot be told apart. Uses an entitlement that Apple rarely approves | Companion extensions | L | Message parsing, source selection | Reply parsing test, scripts compile |
| Spotify web player | Missing | No code | Same extensions | M | As above | – |
| Mail through Apple's Mail app | Built, not proven | Mail must be open. Reads run on the main thread, limited to 2 seconds. Order of the inbox is assumed to be newest first | Replace with Gmail and Outlook accounts, keep as an option | L | Sync, expiry, quiet hours | Notice logic test, script compiles |
| Gmail and Outlook accounts (OAuth) | Missing | The app has no network access by design | See `INTEGRATION_FEASIBILITY.md` | L | Token expiry, sync state | – |
| Calendars from this Mac, including Google and Outlook | Built, not proven | No current event or end time | Show both, add per-calendar notices | M | Time zones, current event | Reminder test |
| Meeting links and Join | Built, not proven | Provider shown only in a tooltip | Show provider and time left | S | Exists | Link safety test |
| Reminders before meetings | Built, not proven | One rule for all calendars, no quiet hours | Per-calendar rules, quiet hours | M | Rule tests | Rule test |
| App icon | Works | None known | Keep, compare at 16 points | S | – | In the app target, built with every release |
| About page | Partial | No build number, licenses, acknowledgements, privacy policy or email address | Add them | S | Page opens | Builds and runs on the MacBook Pro. The page itself was not viewed there |
| Updates | Missing | No network access, and the repository is private | See feasibility | M | Version comparison | – |

## Architecture findings

Good and worth keeping: one direction of module dependencies, one owner for stored data, injected services, no force unwraps in the paths audited, warnings as errors, one third-party package.

| # | Finding | Priority | Proposed fix |
| --- | --- | --- | --- |
| A1 | A dozen files repeat the same load and save code for settings (77 calls to `UserDefaults`), and none can reset | High | One small property wrapper or helper with a default value, so reset and tests come free |
| A2 | AppleScript runs on the main thread. A slow app gets a 60-second rest after one slow call, but that call can still freeze the interface for up to 2 seconds | High | Replace with extensions and accounts. Where scripts stay, keep the rest rule |
| A3 | A Droplet has no declared settings view or sync state, so Settings knows three of them by name | High | Extend the `Droplet` contract with an optional settings view and connection state |
| A4 | Style values are written inside views | Medium | Tokens first, then move one screen at a time |
| A5 | Island size limits are constants | Medium | Pass them in from settings |
| A6 | Now Playing mixes four sources in one Droplet with an automatic rule | Medium | A source list with a user-set priority |
| A7 | Turning covers on or off waits for the next track | Low | Refresh on change |
| A8 | Calendar and mail notices ignore Focus and have no quiet hours | Medium | One notice policy that every module uses |

## Checks this audit relies on

- 74 package tests pass on a cloud Mac and on the MacBook Pro (macOS 27.3).
- The UI walk passes on a macOS 27.0.1 virtual machine, including a real drag in Settings.
- The release build starts on macOS 15.8.3 and 26.7.3. macOS 14 and Intel are untested.
- Nobody has yet connected a real calendar, mailbox, browser or music app in version 0.2.
- Open question: after the last start on the MacBook Pro, processor use reached about 50% for roughly 10 seconds, then settled at 0.1 to 0.3%. Memory peaked at 167 MB and settled near 139 MB, compared with 86 to 94 MB before. Whether someone was using the app then is unknown. Measure it again in milestone 1.
