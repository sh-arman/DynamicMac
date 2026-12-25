# DynamicMac 0.3: bug report

23 December 2026. **Confirmed** means the code can only behave this way, or it was measured. **Suspected** means the code points to it, but it must be reproduced on the Mac before the fix counts.

## Windows and animation

| # | Severity | Problem | Cause | Status |
| --- | --- | --- | --- | --- |
| W1 | High | Jump or flicker when opening and closing | The window gets a new size at once, before the animation starts, and is cut back after a fixed time that does not know when the animation ended (`IslandController.apply`) | Cause confirmed, visible effect suspected |
| W2 | High | The island does not morph | Closed, notice and open are three separate layouts that fade into each other. Open content appears at its full size and is cut off by the growing shape | Confirmed |
| W3 | High | It does not look like part of the notch | The top corners have radius 0. There is no curve into the top edge | Confirmed |
| W4 | Medium | Content can shift sideways by half a point | The closed window has no margin and the others have 24 points, and odd widths are rounded separately | Confirmed in the calculation. Not on your Mac, whose notch is an even 160 points wide |
| W5 | Medium | One action starts several animations | Opening by drag, editing and closing change page, editor and state one after another. Each resizes the window and starts its own animation | Confirmed |
| W6 | Medium | The closed island jumps in width between two songs | The width follows the module's status at once, without a delay | Confirmed |
| W7 | Medium | A display change closes an open island | Any change in display facts, even the height of the menu bar, destroys and recreates the window | Confirmed |
| W8 | Low | Undefined window behavior | The app calls `resignKey()` directly, which Apple's documentation says not to do | Confirmed |
| W9 | Low | The closed island is half a point taller than the notch | The window is 28 points high and the notch 27.5 | Measured on your Mac |

## State

| # | Severity | Problem | Cause | Status |
| --- | --- | --- | --- | --- |
| S1 | High | State can disagree with itself | It is split over the state machine, visible size, page, editor flag, notice and several timers | Confirmed |
| S2 | Medium | Hover timing cannot be adjusted | 140 ms to open, two checks 200 ms apart to close | Confirmed |
| S3 | Medium | The island may reopen after Escape or the shortcut while the pointer rests on the notch | The shrinking window can report the pointer as newly entered | Suspected |
| S4 | Medium | No pin, no collapse delay, no choice of activity | Never built | Confirmed |

## Notices

| # | Severity | Problem | Cause | Status |
| --- | --- | --- | --- | --- |
| N1 | **High** | "Time is up", meeting reminders and new mail are lost when the island is open | A notice is refused while the island is open and nothing keeps it. A meeting is already marked as reminded, so it never comes again. The timer sound still plays | Confirmed |
| N2 | High | A new notice replaces the current one | No queue and no priority. A copied text can remove a meeting reminder | Confirmed |
| N3 | Low | Notices appear on every display | They are sent to all islands | Confirmed. May be wanted, so it becomes a setting |

## Performance and system

| # | Severity | Problem | Cause | Status |
| --- | --- | --- | --- | --- |
| P1 | High | The app can freeze for up to 2 seconds | Questions to Music, Spotify, browsers and Mail run on the main thread | Confirmed |
| P2 | Medium | Work continues while the Mac's display sleeps | Only the clipboard stops. Music, mail and calendar timers keep running | Confirmed |
| P3 | Medium | Regular checks instead of events | Pointer every 200 ms while open, music every 5 seconds, calendar every 30 | Confirmed |
| P4 | Medium | Memory grew from 95 to 164 MB in 3 minutes of use | Unknown | Open. Later it was 135 MB with a peak of 267 MB. A leak check needs a special test build |
| P5 | Medium | High processor use while the island animates, about 30% of one core | Mostly drawing, according to the earlier check | Measured earlier |
| P6 | Medium | macOS warns 8 times at each start that a security check runs on the main thread | Not found yet. Our only direct security check runs once, so it does not explain all 8 | Warning measured |
| P7 | Low | macOS warns that a window without keyboard focus was asked to take it | Not found yet | Warning measured |

## Settings

| # | Severity | Problem | Status |
| --- | --- | --- | --- |
| U1 | Medium | Text scrolls up under the page title, as in your second picture | Confirmed |
| U2 | Low | The focus ring stays on General while another page is selected | Confirmed |

## Gaps in testing

- The 11 island tests cover rules and sizes. No test opens the window, interrupts an animation or changes a display.
- Real use of calendar, mail, browser media, Spotify, full screen and several displays has not been recorded.

## Fix order

1. N1 and N2, because information is lost.
2. S1, then W1, W2, W4 and W5 together. They share one cause: state and window are changed in small separate steps.
3. P1, P2 and P6.
4. S3, W6, W7, W8, W9, P7, U1, U2.
5. W3 with the new visual design in milestone 2. S2 and S4 with the new state machine and the layout settings.
