# DynamicMac 0.3: test plan

## Levels

| Level | Proves | Does not prove |
| --- | --- | --- |
| Package tests | Rules, storage, parsing, state | How it looks or feels |
| UI walk on a test Mac | Pages open, controls act, drags work | Notch, real accounts |
| Runs on your Mac | Speed, memory, signing | How smooth it feels to you |
| By hand on your Mac | Notch, permissions, real apps | – |

Each milestone report names what was run, what a person saw and what is untested.

## New automated tests

| Area | Cases |
| --- | --- |
| State machine | Every allowed and refused transition. Open during close and the reverse. Pinned, drag and typing block closing. 1,000 random event orders never reach an invalid state |
| Timing | Hover and collapse delays with a test clock, no reopening until the pointer has left |
| Window | The same window object after 100 openings, one window for each display, valid place after a display change, sleep and wake |
| Activities | Priority, queue, two at once, expiry, quiet hours. **A timer that ends while the island is open is still shown** (fails today) |
| Layout | Every value persists, limits on small displays, presets, restore, old settings still load |
| Dock and menu bar | All four combinations, always a way back to Settings |
| Media | Source choice, a stopped source, malformed answers, answers that never come |
| System monitor | Counter overflow, no battery, values that are not available |
| Cleaner | Only temporary folders. Never outside the allowed folder, links are not followed, nothing without confirmation, cancel, partial failure |
| Mole connection | Missing, too old, unknown output, failure, cancel. Arguments come from a fixed list |
| Calendar | Time zones, daylight saving, repeated and all-day events, refused permission |
| Notes | Autosave, search, damaged text, migration of the database |
| Calculator | Order of operations, functions, division by zero, very long input, nothing is executed as code |
| Mail | Expired sign-in, revoked access, no network, disconnect deletes tokens and stored data |
| Performance | Search time, sampling cost, no work while asleep |

All existing tests stay. Tests never use your clipboard, accounts, files or the real data folder.

## By hand on your Mac

1. The notch: 20 openings by hover, 20 by click, fast reversals, recorded in slow motion.
2. Full-screen video, Spaces, Mission Control, Stage Manager.
3. A second display: connect, remove, change resolution, close the lid.
4. Sleep and wake with music and a running timer.
5. Files from Finder, Photos and Mail, and out again.
6. Modules dragged with a real mouse, then a restart.
7. Each music source: title, cover, pause, skip, seek.
8. Each permission: allow, refuse, take back.
9. Dock and menu bar icon in all four combinations.
10. Cleaning with a prepared test folder first.
11. Gmail and Outlook with accounts you choose.
12. VoiceOver, keyboard only, Reduce Motion, Increase Contrast.

## Performance

Measured the same way at the start and after every milestone, on a release build. The baseline is in `V03_AUDIT.md`.

| Situation | Target, a goal and not a result |
| --- | --- |
| Idle | Under 0.5% of one core |
| Music playing, closed | Under 1% |
| System monitor open | Under 3% |
| Opening | No blocked frame over 33 ms |
| Memory | Settles after 100 openings and does not keep growing |

## Not testable here today

macOS 14 and Intel, because no machine is available. App Review's opinion. How the notch looks in a virtual machine.
