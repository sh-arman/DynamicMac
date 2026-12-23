# DynamicMac

Native macOS productivity app: Swift 6, SwiftUI inside AppKit windows, macOS 14 minimum, open source.

## Commands

```sh
swift test --package-path Packages/DynamicMacKit
xcodebuild test -project DynamicMac.xcodeproj -scheme DynamicMac -destination platform=macOS
xcrun swift-format lint --strict --recursive App Packages/DynamicMacKit/Sources Packages/DynamicMacKit/Tests UITests
```

Building needs a Mac with Xcode 27. On Linux, rely on the CI workflow and say so.

## Hard rules

- Public Apple APIs only. If the documentation does not show it, it does not exist.
- Never log, commit or put in a test real clipboard content, file names or URLs.
- Tests never touch `NSPasteboard.general` or the real data folder.
- Released migrations in `Schema.swift` are append-only.
- Newer APIs need `if #available` and a working fallback down to macOS 14.
- Warnings are errors. Do not silence concurrency errors with `@unchecked Sendable` or `nonisolated(unsafe)` without a written reason.
- No placeholder features. A module is added in the milestone that uses it.
- Ask before adding a dependency, an entitlement or a permission.

## Reporting

Separate what was run, what a person saw, and what is untested. A CI pass is not proof of overlay, permission or cross-app paste behavior.

## Where to look

- Module boundaries and concurrency: `ARCHITECTURE.md`
- Milestones, acceptance criteria, risks: `IMPLEMENTATION_PLAN.md`
- Test levels and the manual script: `TESTING.md`
- Audit, bug report, design and plan for 0.3: `docs/v03/`. It replaces the order in the older files in `docs/`
