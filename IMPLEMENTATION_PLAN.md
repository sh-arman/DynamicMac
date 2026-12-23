# Implementation plan

The owner approved all milestones together on 23 December 2026. `TESTING.md` records what has been checked and what has not.

| Milestone | Scope | Accepted when |
| --- | --- | --- |
| 0 Research | Feature research, plan, risks | Approved 23 December 2026 |
| 1 Foundation | Project, modules, database, logging, settings, CI, platform probes | Zero warnings for a macOS 14 target. A fresh clone builds without a developer account. The app launches and quits from the menu bar. Migration tests pass. Every probe has a written answer. |
| 2 Dynamic Island | Notch and floating modes, states, animation, displays, one battery Droplet | Correct on the built-in display and one external. Survives 20 plug cycles. Clicks beside it reach the app below. Never takes focus on its own. VoiceOver and Reduce Motion work. |
| 3 Clipboard | Monitoring, history, search, pins, categories, quick paste, privacy controls | Copy and paste passes in 8 apps. Concealed and ignored-app copies leave nothing on disk. History survives a forced quit. Denied permission has a working fallback. |
| 4 Integration | Clipboard cards in the island, quick copy, open URL | One correct card per clip. Copying from the island creates no duplicate. Twenty rapid copies leave the newest showing. |
| 5 File Tray | Drop, hold, preview, drag out, pin | Passes with Finder, Mail, Safari and a chat app. Originals are never moved without a setting. Items survive relaunch. |
| 6 OCR and screenshots | Background OCR, screenshot folder, region capture | Fixture text is searchable. A new screenshot appears within 3 seconds. |
| 7 Droplets | Registry, settings, timer, calendar, battery, stay awake, music | All pass the shared contract tests. A disabled Droplet uses no timer, permission or network. |
| 8 Review and release | Independent review, fixes, GitHub release | No open high-severity finding. An 8-hour soak shows no leak growth. Core workflows pass on macOS 14, 15, 26 and 27. |

## Targets

Proposed, checked with a release build on a real Mac.

| Measure | Target |
| --- | --- |
| Idle CPU | Under 0.5% average over 10 minutes |
| Idle memory with 10,000 clips | Under 150 MB |
| Copy to saved | Under 1 second for text, 2 seconds for a 20 MB image |
| Hover to first frame | Under 50 ms |
| Search over 10,000 clips | Under 50 ms at the 95th percentile |

## Platform probes

Answered on a macOS 27.0.1 virtual machine without a notch, using a small sandboxed test app that has since been removed. Rows marked "open" still need a real Mac.

| # | Question | Answer |
| --- | --- | --- |
| 1 | Does a background pasteboard read prompt? | Open. The virtual machine always allows it. The app handles ask, deny and allow. |
| 2 | Can the panel sit over the menu bar? | Yes, at the exact top edge. Open beside a notch and Live Activities. |
| 3 | What does a sandboxed app need to post Command-V? | The Accessibility permission. Open on a real Mac. |
| 4 | Can a sandboxed app notice a file drag? | The global monitor installs. Open with a real drag. |
| 5 | Do global shortcuts work in the sandbox? | Yes, registration succeeds. |
| 6 | Can UI tests reach a non-activating panel? | Yes. |
| 7 | Do file bookmarks survive relaunch? | Open on a real Mac. |

## Risks

| ID | Risk | Likelihood | Impact | Response |
| --- | --- | --- | --- | --- |
| R1 | macOS prompts for or denies background clipboard reads | High | High | Read `accessBehavior`, explain first, offer a manual save command |
| R2 | Secrets are stored in history | High | High | Check type markers before content, ignored apps, local patterns, pause, retention, one-click erase |
| R3 | Automatic paste needs an alarming permission | High | Medium | Copy-only by default, automatic paste opt-in |
| R4 | The island collides with Live Activities or menu bar items | High | Medium | Per-display off switch, compact width limit |
| R5 | The overlay blocks clicks or takes focus | Medium | High | Non-activating panel, hit testing limited to the visible shape |
| R6 | A macOS update changes window or notch behavior | Medium | High | Public APIs only, test each beta and the oldest supported version |
| R7 | Polling drains the battery | Medium | Medium | Adaptive interval, stop when locked or asleep |
| R8 | Large images exhaust memory or stall the UI | Medium | High | Size limit, downsampling, off-main work |
| R9 | A crash or failed migration damages data | Low | High | Transactions, backup before migration, tests |
| R10 | Capture, deletion and our own writes race | Medium | Medium | One owner for writes, remembered change count, unique content hash |
| R11 | Retain cycles in panels, monitors and streams | Medium | Medium | Explicit start and stop, leak tests |
| R12 | Wrong source app, or an ignored app is recorded | Medium | Medium | Treat the source as a guess, skip when unsure |
| R13 | Copied content is malicious | Low | High | Never open links automatically, no remote loading in previews, sandbox |
| R14 | Private content reaches logs | Low | High | No content in logs, reviewed every milestone |
| R15 | The sandbox blocks a feature | Medium | Medium | Probe first, decide once |
| R16 | Names or designs are too close to other products | Medium | Medium | Original design; review product names before release |
| R17 | Scope grows | High | Medium | Milestone gates |
