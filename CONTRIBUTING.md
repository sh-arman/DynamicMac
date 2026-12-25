# Contributing

Bug reports and small, focused changes are welcome. For a new feature, open an issue first.

## Reporting a bug

Say which version, which macOS and which Mac, what you did, what you expected and what happened. Leave out real clipboard content, file names, mail and personal screenshots. Report security problems as [SECURITY.md](SECURITY.md) describes, not in an issue.

## Changing the code

1. You need a Mac with Xcode 27. Building is described below.
2. Read [ARCHITECTURE.md](ARCHITECTURE.md) for the modules and [TESTING.md](TESTING.md) for the tests.
3. Start a bug fix with a test that fails.
4. Run the commands below before you open a pull request.

```sh
swift test --package-path Packages/DynamicMacKit
xcrun swift-format lint --strict --recursive App Packages/DynamicMacKit/Sources Packages/DynamicMacKit/Tests UITests
```

## Building

You need Xcode 27. The app runs on macOS 14 or later.

```sh
git clone https://github.com/sh-arman/DynamicMac.git
open DynamicMac/DynamicMac.xcodeproj
```

Press Run. No developer account is needed. The app appears in the menu bar and in the Dock. Each can be turned off in Settings, General.

macOS may forget granted permissions after each ad-hoc signed build. To avoid that, copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and enter your team ID. Git ignores that file.

To test, run `swift test --package-path Packages/DynamicMacKit`. The app is written in Swift 6 with SwiftUI inside AppKit windows. [ARCHITECTURE.md](ARCHITECTURE.md) explains the modules. The only dependency is [GRDB](https://github.com/groue/GRDB.swift), for the database.

## Rules

- Public Apple APIs only.
- Newer APIs need `if #available` and a way that works on macOS 14.
- Warnings are errors.
- Never change a migration in `Schema.swift` that was released. Add a new one.
- Tests never touch the real clipboard or the real data folder.
- Ask before you add a dependency, an entitlement or a permission.
- In the pull request, keep apart what you ran, what you saw yourself and what is untested.

Your contribution is under the [MIT license](LICENSE).
