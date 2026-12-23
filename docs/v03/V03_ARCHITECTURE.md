# DynamicMac 0.3: architecture

The foundation stays: one app, Swift packages with one direction of dependencies, SwiftUI inside AppKit windows, one database, one settings store, macOS 14 or later, public APIs only. Five things change.

## 1. One state machine

`IslandMachine` grows from three states to the eight you named and becomes the only place that decides anything.

| State | Leaves to |
| --- | --- |
| idle | hovering, active, expanding, dragging |
| hovering | expanding, idle |
| active (compact activity) | hovering, expanding, dragging, idle |
| expanding | expanded, collapsing, dragging |
| expanded | collapsing, pinned, dragging |
| pinned | expanded, collapsing |
| dragging | expanded, collapsing |
| collapsing | idle, active, expanding, dragging |

It is a plain value: events go in, a new state and a list of effects come out. Size, page and window follow from the state and never change by themselves. Timers get their clock from outside, so tests can move time. A reversed animation is a normal transition, not a special case.

## 2. One steady window

**Goal:** the window has the size of the largest island plus its shadow and never changes while anything moves. Only the content animates, so nothing can jump.

**To prove first:** clicks beside the closed island must still reach the menu bar. A small test decides between two ways:

1. The window ignores the mouse, except when the pointer is over the visible shape.
2. If that is unreliable: the window still changes size, but only in full steps before opening and after the animation has reported its end. macOS 14 offers that report.

A display change moves the existing window. It is only recreated when a display disappears.

## 3. Activity center

Replaces the single status and the notices.

```
Activity: id, source, priority, starts, ends, compact view, expanded view, action
ActivityCenter: add, update, remove, front, second, waiting
```

Modules publish activities. The center sorts, queues, applies quiet hours and limits floods. The state machine only learns whether there is something to show. A lost reminder becomes impossible by design, because an activity stays until it was shown or has expired.

## 4. Layout as data

One saved `IslandLayoutSettings` value with size, position, timing, compact content, module order and module size. A preset is one such value. The live preview is the real island reading the same value. Today's settings are converted once.

## 5. Work off the main thread

Scripts for players, browsers and Mail move to one background worker with a time limit for each app. One activity switch pauses every module while the display sleeps, as the clipboard already does.

## New modules, each created in its milestone

| Module | Contents |
| --- | --- |
| `SystemKit` | Samples of CPU, memory, disk, network, battery and thermal state |
| `CleanKit` | Scan, plan, confirm, run, log. No interface code |
| `NotesKit`, `CalculatorKit` | Storage and a real parser |
| `AccountKit` | Sign-in in the system window, tokens in the Keychain, sync |

No new third-party package is planned.

## Cleaning and the sandbox

**The facts**

- An app in Apple's sandbox can start another program, but that program gets the same limits. Mole started this way could not clean anything. This comes from Apple's developer support.
- The Mac App Store requires the sandbox. It also forbids installing extra code and asking for administrator rights.
- Apple offers one public way out: a script that **you** put into a special folder. The app can run it and cannot write to that folder. Apple describes it for scripts supplied by the user. Whether App Review accepts it for cleaning is unknown.
- Mole 1.69.0 on your Mac gives previews without a terminal: cleaning in 30 seconds, optimizing in 8.
- **Without a terminal, Mole's own script says that user-level cleaning "will proceed automatically".** I read this and did not run it. So an app that starts a real clean in the background would skip Mole's confirmation, which your rules forbid.
- Mole's previews are text without a stable format, except for status, history and the app list. Its documented options do not let us clean a selection.
- A preview also writes to Mole's own log and replaces its last preview list.

**The options**

| | A. Keep the sandbox (recommended) | B. Two editions | C. Leave the sandbox |
| --- | --- | --- | --- |
| Cleaning | Our own, in folders you allow | A for the App Store, full Mole control in the download | Everything direct |
| Mole | Optional: preview in the app, real cleaning in Terminal, where Mole asks you itself | Same, plus more in the download | Direct |
| App Store | Remains possible | Possible for one edition | Not possible |
| Risk to your Mac | Lowest. A bug cannot reach files outside the allowed folders | Medium, and two apps to maintain | Highest. A bug could reach all your files |

**Recommended design**

1. **Our own cleaner.** You choose what it may look at, such as caches, logs, old installers in Downloads. It scans, shows every item with its size, you select, confirm, and it moves the items to the Trash. Space counts as reclaimed only once the Trash is emptied, and the app says so. This needs write access to the folders you choose, a new permission that I will ask you about in that milestone.
2. **Mole as a partner.** Off by default. If you set up a small script that you can read first, the app shows Mole's version, status, app list and cleaning preview. "Clean with Mole" opens Terminal, and Mole asks its own questions there.
3. **Fixed rules.** Fixed path to `mo`, arguments only from a fixed list, never `sudo`, a time limit, cancel, and a log of every run. System status from Mole contains your IP address, host name and running commands, so only the needed numbers are kept, and never written to a log.
4. **Deep Clean and Optimize** go through Mole only, because they need access that our app should not have. The app makes no promise about speed.
5. **The uninstaller** moves an app and its related files to the Trash after a preview. It needs the App Management permission, which must be proven in the sandbox.

## What macOS allows

| Wish | Answer |
| --- | --- |
| Dock icon on and off | Yes, public. Some developers report odd behavior when switching, so it needs a test by hand |
| CPU, memory, network, battery, thermal state | Yes. They work on your Mac in a normal program. Inside the sandbox is to prove |
| GPU use | Only through undocumented keys: "Not Available" |
| Temperatures, fans | No public way. The app shows macOS's own thermal level: normal, fair, serious, critical |
| Top processes | Apple says the process list is closed to sandboxed apps. Possible through Mole's status if connected |
| Song from any app | No. Only the sources we connect |
| Visualizer from real sound | Public from macOS 14.4 with a permission. There is no public way to check that permission |
| Other apps' notifications | No |
| Position of the notch island | Fixed by the hardware |

## Security

Everything from the current review stays: sandbox, no logs with content, checked links, size limits for foreign data. New: the cleaner has a list of allowed folders, resolves links before every action and refuses anything outside, and checks each item again right before moving it. Tokens stay in the Keychain. Network access is added only with your approval and only for services you connect.

## Sources

[App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) (2.4.5, 2.5.2, read as a summary), [user scripts outside the sandbox](https://developer.apple.com/documentation/foundation/nsuserunixtask), [inherited sandbox](https://developer.apple.com/forums/thread/706390), [process list in the sandbox](https://developer.apple.com/forums/thread/661372), [song titles since macOS 15.4](https://github.com/feedback-assistant/reports/issues/637), [system audio sample](https://github.com/insidegui/AudioCap), [Dock switching reports](https://developer.apple.com/forums/thread/67584), [Mole](https://github.com/tw93/Mole).
