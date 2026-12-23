---
name: swift-development
description: Swift 6 conventions and build commands for DynamicMac. Use when writing or changing any Swift file in this repository.
---
# Swift development

1. Read the module you are changing and its row in `ARCHITECTURE.md`.
2. Write the smallest change that solves the task. Add an abstraction only for a second real use or a test boundary.
3. Run the format, test and build commands in `CLAUDE.md`.

## Conventions

- Prefer value types. Use an actor for shared mutable state off the main thread.
- `App`, `AppShell` and `DesignSystem` are main-actor by default. Mark a type `nonisolated` when it must leave the main actor.
- Use typed throws at module boundaries. Never swallow an error: handle it, show it or log it.
- Use `Log.<module>`. Mark error text from outside the app as private.
- Prefer structured concurrency. Store and cancel any unstructured `Task`.
- Capture `self` weakly in closures stored by AppKit objects, monitors and notification observers, and remove them explicitly.
- Guard newer APIs with `if #available` and keep a fallback for macOS 14.
- Comments explain why, not what.
