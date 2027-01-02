# Changelog

## 1.2.1 (not released yet)

### Changed
- The About page has the new address of the creator's website and a link to Google Scholar.

## 1.2.0 (26 December 2026)

### Added
- Settings, Privacy & Accounts, Connected Accounts: every account and app DynamicMac uses, with its real state, the time of the last check and a Disconnect button.
- Settings, Advanced: a check-up, Reset Settings, Reset Everything and Uninstall. Reset Everything deletes all data and sign-ins and starts with the welcome screen.
- A copy that was installed again asks whether to continue with the earlier data or to start fresh.
- After disconnecting Gmail, DynamicMac says whether Google confirmed the end of the access. If not, a button leads to your Google account page.

### Changed
- Nothing connects by itself. Calendar, Mail, Music, Spotify and YouTube in Safari or Chrome each wait for a click, also when macOS still remembers the permission. What you used before the update stays connected.
- Reset Settings no longer touches your connections. Uninstall moved from General to Advanced.

### Fixed
- A sign-in that was left in the Keychain without its data is removed at the next start of the same build.

## 1.1.2 (26 December 2026)

### Added
- Uninstall DynamicMac under Settings, General. It deletes everything the app saved, signs out of your accounts and shows the app in Finder, for you to move it to the Trash.

### Fixed
- After an update, Sign In Again and Sign Out no longer fail because of the sign-in that the earlier version saved.

## 1.1.1 (26 December 2026)

### Added
- A click on a clip shows "Copied" on the clip itself, and each row of the clipboard page has a Copy button under the pointer.
- Gmail through the accounts of your Mac, like Outlook, for mail and calendar. Signing in inside the app is still there.

### Fixed
- A video or song shows soon after it starts. The app waited for a message that macOS never sends, and noticed the video only at its next routine look.
- A page that still loads no longer keeps the browser unasked for a minute.
- A copy shows up sooner while you use the Mac, and copying from the history is confirmed at once.
- Command Search no longer has a blue frame when the window opens. The frame appears once you use the Tab key.
- When Google does not know the app any more, the Mail page says so instead of opening a broken page.
- macOS no longer asks for the password of your keychain after an update. DynamicMac first asks whether you want to keep your Gmail sign-in, which needs the password once, or sign in again.

## 1.1.0 (26 December 2026)

The first public release.

### Added
- The mail card shows the first words of messages from Apple Mail, and the account when there are several.
- The calendar card shows the next event when today is free, and a way back to today.
- An Overview preset: calendar, mail and system.

### Changed
- The system card is a quarter lower when it is wide, and the mail card gets that room.
- The dashboard uses the arrangement of the island.
- Tabs and buttons of the island each stand in one bar.
- A long title scrolls once, and again under the pointer. The bars of the player move in steps.

### Fixed
- A meeting that was over showed a negative time in the week and month of the calendar card.
- In a small window the calendar page and the options no longer cut off other parts, and the presets no longer overlap.
- Small gray texts are easier to read.

## 1.0.0, 25 December 2026, not published

### Added
- A Take Screenshot button in the island. Copying text from the screen stays in the command search and on its shortcut.
- Take Screenshot beside Focus on the timer card, and a new, smaller system card with battery, processor, memory and a round Clean button, which moves app caches and old logs to the Trash with one press.
- Documents for contributing, security, installing and problems.
- The mail card scrolls through the whole inbox, read and unread. Unread messages have a dot.

### Changed
- The app is 58% smaller: 16.8 MB instead of 39.7 MB.
- Less processor time at rest and while the island moves. The numbers are in `docs/performance`.
- Low-power mode reaches every part of the app.

### Fixed
- When macOS refuses a screenshot although its switch is on, the Permissions page opens and says what to do.
- The last words of a note are saved when the app quits right after typing.
- An error in the file tray stays visible.
- A screenshot from a Retina display is pasted in its real size.
- No more "Screenshot copied" when nothing could be copied.
- The privacy policy names both things the app goes online for.

### Removed
- The helper for a Chrome extension that could no longer be set up. YouTube in Chrome works through Chrome's own setting.

## 0.3.0, December 2026, not published

One window for every feature, the calendar with day, week and month, notes, calculator, system monitor, cleaner, notifications, downloads, command search, Gmail and Google Calendar, YouTube in Chrome and Safari, layouts for the island.

## 0.2.0, December 2026, not published

New design with light, dark and custom looks, settings, media, mail and calendar cards.

## 0.1.0, December 2026, not published

Island, clipboard history, file tray, text in images, timer, battery and stay awake.
