---
name: macos-architecture
description: Module boundaries, window and focus rules, and the public-API rule for DynamicMac. Use when adding a module, window, system service, permission or Droplet.
---
# macOS architecture

## Before adding anything

- Check Apple's documentation for the API and its macOS version. If it is not there, do not use it.
- Put system calls in `PlatformKit`, behind a protocol only if a test must replace them.
- Create the service in `AppContainer` and pass it down through initializers.
- Create a module only in the milestone that ships it.

## Windows and focus

- The app has no Dock icon, so call `NSApp.activate()` before opening a normal window.
- The island is a non-activating `NSPanel`. It never becomes key unless the user is typing in it.
- Animate content inside a fixed panel instead of resizing the window each frame.
- Transparent areas must pass clicks through.
- Never cache an `NSScreen`. Recompute from the current screens after a change, and coalesce bursts of notifications.

## Permissions

- Ask when the user turns on the feature, after explaining why.
- Every feature needs a designed state for denied and revoked.
- A new entitlement needs the owner's approval and a line in `ARCHITECTURE.md`.
