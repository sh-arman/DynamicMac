# Bug report

25 December 2026, states brought up to 1.2.0 on 26 December. "Read" means found in the code and not yet seen while the app runs.

| ID | Bug | Weight | Found by | State |
| --- | --- | --- | --- | --- |
| R1 | A note loses its last words if the app quits within 0.3 seconds after typing. The save waits for a pause, and quitting does not wait for the save (`NotesService.save`) | High, user data | Read | Fixed, test `quittingRightAfterTypingLosesNothing`, passes |
| R2 | When a change in the file tray fails, its message is erased at once, because the list is read again and that clears it (`TrayService.change`) | Medium | Read | Fixed, test `aFailedChangeIsTold`, passes |
| R3 | A screenshot of a Retina display is pasted at twice its size. The PNG does not say that it has two pixels per point (`AreaCapture.read`) | Medium | Read | Fixed, test `aRetinaPictureKeepsItsSizeInPoints`, passes |
| R4 | "Screenshot copied" and "Text copied" also show when the storage could not be opened and nothing was copied (`AppContainer.capture`) | Low | Read | Fixed, no test |
| R5 | The privacy policy says first that only mail and calendar use the internet, and later that video pictures do too | Medium, trust | Read | Fixed, no test |
| R6 | The app draws much more than it needs to while media plays: 6 to 8% of a core, 62% of it display updates | High | Measured, build 30 | Better in 1.1.0: the graphics chip at about 2% instead of 14%, and 11% less energy, measured with a made-up song. With a real player: not measured |
| R7 | Moving the island costs 27% of a core and 44% in WindowServer for as long as it moves | High | Measured | Partly better in 1.1.0: 24% of a core and less energy. WindowServer stays at about 45%, even with an empty island |
| R8 | Dark look: white text on the light blue of selected buttons is hard to read | Low | Pictures of sample data | Fixed, seen in the pictures |
| R9 | Dark look: a thin light frame around the sidebar | Low | Pictures | Fixed, seen in the pictures |
| R10 | Light look: file icons are white on white in the Downloads card | Low | Pictures | Fixed, seen in the pictures |
| R11 | Scan in the cleaner is black on dark grey in the drawn picture. Glass may not draw off screen | Unknown | Pictures | To be looked at on a real screen |
| R12 | Take Screenshot asks for a permission whose switch is on. macOS keeps the switch of a copy from before the signing certificate and does not accept it for the new one (macOS log, 25 December) | Medium | Arman | The app cannot change this. It now opens Permissions and names the way out |
| R13 | After a quick clean, the X on the system card still says Stop to the pointer and VoiceOver, because the views never hear that the work is over (`Cleaner.task`) | Low | Click-through in the cloud | Fixed, test `viewsHearThatTheWorkIsOver` fails without the fix and passes with it; the click-through passes |
| R14 | The unread dot of the mail card is cut off by the scrolling list | Low | Pictures | Fixed, seen in the pictures |

## Reported by Arman

| Report | State |
| --- | --- |
| Gmail sign-in fails | Solved in 1.1.1 with a new project at Google. Confirmed by Arman |
| The app feels heavy | See R6 and R7. The app itself went from 39.7 to 16.8 MB |
| YouTube in Chrome | Confirmed by Arman on 24 December, with Allow JavaScript from Apple Events. That it showed 40 seconds late is solved in 1.1.1, confirmed too |
| A deleted and newly installed copy is still connected to everything | Solved in 1.2.0, tested with a copy with made-up data. Cause and tests are in [PERSISTENCE_AUDIT.md](PERSISTENCE_AUDIT.md). Not yet confirmed by Arman |
