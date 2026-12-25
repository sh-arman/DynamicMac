# Bug report

25 December 2026. "Read" means found in the code and not yet seen while the app runs.

| ID | Bug | Weight | Found by | State |
| --- | --- | --- | --- | --- |
| R1 | A note loses its last words if the app quits within 0.3 seconds after typing. The save waits for a pause, and quitting does not wait for the save (`NotesService.save`) | High, user data | Read | Fixed, test `quittingRightAfterTypingLosesNothing`, not run yet |
| R2 | When a change in the file tray fails, its message is erased at once, because the list is read again and that clears it (`TrayService.change`) | Medium | Read | Fixed, test `aFailedChangeIsTold`, not run yet |
| R3 | A screenshot of a Retina display is pasted at twice its size. The PNG does not say that it has two pixels per point (`AreaCapture.read`) | Medium | Read | Fixed, test `aRetinaPictureKeepsItsSizeInPoints`, not run yet |
| R4 | "Screenshot copied" and "Text copied" also show when the storage could not be opened and nothing was copied (`AppContainer.capture`) | Low | Read | Fixed, no test |
| R5 | The privacy policy says first that only mail and calendar use the internet, and later that video pictures do too | Medium, trust | Read | Fixed, no test |
| R6 | The app draws much more than it needs to while media plays: 6 to 8% of a core, 62% of it display updates | High | Measured, build 30 | Being fixed. A separate clock (7790d98) is being measured |
| R7 | Moving the island costs 27% of a core and 44% in WindowServer for as long as it moves | High | Measured | Cause being looked for, one part at a time |

## Reported by Arman and not confirmed as solved

| Report | State |
| --- | --- |
| Gmail sign-in fails | The error 403 came from the project at Google. Build 28 and later name the reason on the Mail page. Needs another try by Arman |
| The app feels heavy | See R6 and R7. The app itself went from 39.7 to 16.8 MB |
| YouTube in Chrome | "Works fine" on 24 December, with Allow JavaScript from Apple Events |
