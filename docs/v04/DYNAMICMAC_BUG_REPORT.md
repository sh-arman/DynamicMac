# DynamicMac: bug report

23 December 2026, build 20. Order: worst first. Details are in the audits named in the last column.

| # | Bug | Root cause | Severity | Where it is handled |
| --- | --- | --- | --- | --- |
| 1 | The Mac gets hot | Not proven. Without sound the app makes no measurable difference. Chrome, and builds and installs of this app, were the large loads. Video and the pinned island are not measured | Critical | Performance audit |
| 2 | System Monitor, Cleaner and others open a second window | Settings and modules are two windows | Critical | Architecture A1 |
| 3 | YouTube shows a Chrome icon, no video picture, no controls | The setup in Chrome is not finished, and it is too hard | Critical | Integration I4 |
| 4 | Gmail and Outlook cannot be connected, and the page does not say why | No client IDs in build 21, and the rows are hidden. Google's ID has arrived since, Microsoft's has not | Critical | Integration I1 |
| 5 | Mail and Music have no page | They exist only as cards | High | Architecture A2 |
| 6 | The calendar asks to connect again | New signature since build 19 | High, once | Integration I3 |
| 7 | "Titles can be read" has a green check while the controls are missing | The state covers only the permission | Medium | Integration I4 |
| 8 | "Unread messages from Gmail, Outlook and Apple Mail" is not true for this build | Fixed text | Medium | Integration I1 |
| 9 | Chrome is asked twice as often while the island and a music or YouTube settings page are open | Each of them starts its own loop, and only overlapping looks are joined | Medium | Performance P2 |
| 10 | Mail is asked every 3 seconds as long as the pinned island shows its card | The card counts as "the user is looking" | Medium | Performance P3 |
| 11 | Memory once reached 182 MB, with a peak of 280 MB | Not proven. Up to 200 drawn pictures are now limited to 24 MB. Build 20 still reached 285 MB, peak 409 MB, with many objects of Apple's text recognition: see Performance P8 | Medium | Performance audit |
| 12 | Text over glass is reported as low in contrast on one page | The glass lets the desktop through | Low | Last milestone |
| 13 | The settings window opens at every start | No fault: the option "opensSettingsAtLaunch" in General does this. With one window it will open the main window instead | Low | Milestone 1 |

For each: the current and expected behavior, the files, the fix and the test are in the linked section.

## Checked and fine

- 182 package tests pass. All pages of the main window and the settings were clicked through on a cloud Mac.
- No crash reports on the owner's Mac.
- Services exist once. No module makes a second copy when it is opened again.
- Closing a window frees its content, so nothing works on unseen.
- Work stops while the display sleeps.
- Opening the island, the settings and the main window many times does not add memory each time.
- Keys for accounts are only in the Keychain. Logs hold no content.
