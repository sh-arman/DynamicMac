---
name: macos-testing
description: How to choose, write and report tests for DynamicMac. Use when adding tests, fixing a bug, or checking a milestone's acceptance criteria.
---
# macOS testing

1. Test logic in the package with Swift Testing. Use real SQLite in a temporary folder, not a mock.
2. Replace only system boundaries with fakes: pasteboard, screens, clock, event posting.
3. Use XCUITest for a complete path through the app, not for single views.
4. Use the manual script in `TESTING.md` for overlays, permissions and other apps.

## Quality

- A test must fail if the behavior breaks. Check this once by breaking it.
- Test edge cases that can really happen: denied permission, full disk, unplugged display, rapid copies, a huge image.
- Never sleep for a fixed time. Inject a clock or wait for a condition.
- Never skip or weaken a failing test to get a green build.

## Report

List what ran with its result, what a person checked with the Mac model and macOS version, and what was not tested.
