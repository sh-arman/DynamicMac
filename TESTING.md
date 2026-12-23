# Testing

| Level | Tool | Covers |
| --- | --- | --- |
| Unit and integration | Swift Testing, in the package | Logic, real SQLite in temporary folders, view models with fake services |
| UI | XCUITest, in `UITests` | Launch, settings, quit |
| Performance | Instruments | The targets in `IMPLEMENTATION_PLAN.md` |
| Manual | The script below | Anything that depends on real windows, displays, permissions or other apps |

Commands are in `CLAUDE.md`. CI runs formatting, package tests, the launch test and a release build on macOS 27.

## Rules

- Tests never use the general pasteboard or the real data folder. UI tests pass `--temporary-data`.
- Every bug fix starts with a failing test when the bug can be reproduced in one.
- Record the Mac model, macOS version and result for every manual run.

## Manual script: Milestone 1

1. Clone into a new folder, open the project and press Run without changing signing. The menu bar shows a capsule icon and the Dock does not show the app.
2. Choose Settings from the menu. The window opens in front and says storage is ready.
3. Turn on Open at login. System Settings, General, Login Items lists DynamicMac. Turn it off again.
4. Turn on Reduce Transparency in System Settings. The storage card becomes opaque and readable.
5. Navigate the window with VoiceOver. Every control has a spoken name.
6. Quit from the menu. No DynamicMac process remains in Activity Monitor.

Later milestones add their own sections.

## Versions

Core workflows must pass on macOS 14, 15, 26 and 27 before a release. Virtual machines cover older versions but have no notch. Intel builds are produced but untested.
