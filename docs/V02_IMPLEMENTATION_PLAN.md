# Implementation plan for the redesign

Version 0.2.0 is already on the owner's Mac, so the finished redesign is released as 0.3.0. No work starts before the owner approves the order and the choices below.

## Choices for the owner

| # | Choice | Recommended | Why |
| --- | --- | --- | --- |
| 1 | Allow network access for Gmail and Outlook | Yes, only for services the user connects | The brief requires real accounts |
| 2 | Calendars through macOS or direct accounts | macOS | Works now, live updates, no Google review |
| 3 | Browser extensions or Apple Events | Extensions, keep Apple Events until they are proven | Only route with a real chance in the App Store |
| 4 | Apple Developer Program, paid yearly | Join before milestone 5 | Safari extension, permissions that survive rebuilds, App Store |

## Milestones

Each one ends with a build on the owner's Mac, passing tests, updated documents and a short report. The next begins after that report.

| # | Milestone | Main files | Done when |
| --- | --- | --- | --- |
| 1 | **Design system and appearance.** Tokens, components, Custom mode, live preview, restore defaults, one settings store (A1, A4) | `DesignSystem`, all settings classes | Every value persists and resets in tests. Screenshots pass in light, dark and custom |
| 2 | **Settings.** New navigation, General, Clipboard limits and filters, Privacy, full About page | `AppShell`, `ClipboardKit`, `PersistenceKit` | Every control changes behavior. No control without an effect |
| 3 | **Island and modules.** Library with previews, settings for each module, sizes, position, restore layout (A3, A5). New: Pomodoro, Quick Notes, System Monitor, Downloads, Screenshot, Upcoming Meeting | `IslandKit`, `DropletKit`, `BuiltInDroplets` | Drag from library to island, reorder, remove, restart, restore. Real drags in the UI walk |
| 4 | **Calendar and meetings.** Current event, end time, provider, per-calendar notices, quiet hours (A8) | `BuiltInDroplets` | Real calendar data on the owner's Mac |
| 5 | **Music.** Source priority, Safari extension, Chrome extension, Spotify web, covers (A2, A6) | New extension targets, `BuiltInDroplets` | Each of the six sources in the brief played, paused and skipped by hand |
| 6 | **Gmail and Outlook.** Sign-in, Keychain, sync, notices, disconnect | New `AccountKit`, entitlement for network access | Real accounts connected, expired and disconnected |
| 7 | **Quality.** Security review, 8-hour run, accessibility, older macOS, App Store checklist | All | All 14 acceptance criteria have evidence |

Milestones 1 to 4 need nothing from the owner except feedback. 5 needs the Apple account. 6 needs the Google and Microsoft registrations.

### Milestone 1: result

Built on 23 December 2026. 77 package tests and the UI walk pass. The walk switches light, dark and Custom, moves a slider and restores the defaults. Settings of version 0.2 still load.

- Only Custom uses the fine controls. The other modes keep background, opacity and accent color.
- Blur has no public control, so it is the choice between clear and frosted glass.
- Checked in pictures: light, dark, Custom, and Reduce Transparency. Not checked: Increase Contrast, VoiceOver, macOS 14 to 26, the notch.
- The processor use of up to 50% seen before came from opening the island: every step of the animation laid out all widgets again, and the player and mail were asked at the same moment. Now the content is laid out once, and those questions wait until the island is open. In real use on the MacBook Pro an open island then took about 30% of one core while opening and closing five times, and 0.3% at rest. What is left is mostly drawing. Memory rose from 95 to 164 MB in three minutes of use. Whether that is a leak is not known, so milestone 7 repeats it for longer.

## Permissions this would add

| Permission | Milestone | For |
| --- | --- | --- |
| Downloads folder, read only | 3 | Downloads module, off until the user adds it |
| App group | 5 | Safari extension and app sharing playback state |
| Outgoing network | 6 | Gmail, Outlook, online covers |
| Keychain | 6 | Sign-in tokens |

Each is confirmed with the owner in the milestone report before it is added.

## Tests

The 77 tests stay. New ones cover appearance switching and persistence, reset, layout restore, purge by size, source priority, connection states, token expiry, mail and calendar settings, quiet hours and denied permissions. Integration reports use five separate labels: interface built, API built, sign-in tested, real data tested, full workflow verified.

## Risks

| Risk | Response |
| --- | --- |
| Glass makes text hard to read | Contrast check, solid option, screenshots over two wallpapers |
| Google limits or rejects restricted access | Ship the unread count first, which needs no review |
| The Chrome bridge does not work in the sandbox | Keep Apple Events in the download version |
| YouTube changes its pages | Prefer standard media APIs, keep page-specific selectors in one file |
| A large change breaks working features | One milestone at a time, UI walk after each |
| Database changes | New migrations only, backup before each |
