# Final release report

The current version is **1.2.0 (47)**, published on 26 December 2026. The numbered parts are about 1.1.0 (42), the first public release of 25 December. What later versions changed is noted there, and each version has its own part at the end.

| Word | Meaning |
| --- | --- |
| Verified | Done and checked, with the evidence named |
| Not tested | Done, but nobody has checked it independently |
| Blocked | Needs an account, a permission or a step by the owner |
| Not implemented | The app does not have it |

## Short version

- **Verified:** the public download, installing and removing with Homebrew, its checksum and signature, the warning of macOS at the first opening, Gmail with a real account, 222 automatic tests, the click-through, less work for the graphics chip while a song plays.
- **Not tested:** battery life, heat, Music and Spotify with real songs, Outlook through macOS, disconnecting a real Gmail account, macOS 14, Intel.
- **Blocked:** notarization, which needs a paid Apple account, and the check of the Gmail sign-in by Google.
- **Not implemented:** signing in to Outlook inside the app, automatic updates.

## 1 and 2. Bugs

14 bugs are listed in [BUG_REPORT.md](BUG_REPORT.md).

| State | Bugs |
| --- | --- |
| Fixed, with a test that passes | R1, R2, R3, R13 |
| Fixed, seen in drawn pictures | R8, R9, R10, R14 |
| Fixed, no test | R4, R5 |
| Partly better | R6, R7: drawing while media plays and while the island moves |
| Not in the hands of the app | R12: macOS keeps an old screen recording switch. The app says what to do |
| Unknown | R11: the Scan button in the dark look, not yet looked at on a real screen |

## 3 and 4. Features

[FUNCTIONAL_TEST_REPORT.md](FUNCTIONAL_TEST_REPORT.md) lists each module and how it was tested. [LIMITS.md](../LIMITS.md) lists what the app cannot do.

- **Gmail:** Google refused the sign-in on 24 December. With a new project at Google it works since 1.1.1, confirmed by Arman.
- **Not supported:** signing in to Outlook inside the app. The way through the accounts of macOS is not tested.

## 5. Performance

One MacBook Pro with M2 Pro, macOS 27.3, a made-up song. "Before" is build 1.0.0. [All numbers](../performance/PERFORMANCE_BEFORE_AFTER.md).

| | Before | 1.1.0 |
| --- | --- | --- |
| Island open, graphics chip | 14.3% | about 2% |
| Island open, energy of the app | 1.36 / 1.41 mW | 1.27 / 1.19 mW |
| Island open, processor time | 0.71 / 0.72% | 1.01 / 1.02%, **worse** |

- WindowServer still uses about 45% of a core while the island moves. This is not solved.
- **Not measured:** battery life, heat, network activity, all pages in 1.1.0.

## 6 and 7. Size and dependencies

| | Size |
| --- | --- |
| App before (build 28) | 39.7 MB |
| App 1.1.0 | 17.1 MB |
| DMG 1.1.0 | 7.4 MB |

No package was removed, since only GRDB is used and it is needed. The unreachable Chrome extension and its helper are gone. [What made the difference](APP_SIZE_BEFORE_AFTER.md).

## 8 and 9. Repository and authorship

- The repository is public, with a new README, pictures with made-up data, install guide, changelog, license, and guides for contributing and security. No secrets were found in the history or the app.
- The default branch is `arman-main`. A rule protects it against deleting and force-pushing.
- GitHub shows two contributors. The older commits were made by Claude and still say so. New commits carry the name Arman Hasan and name Claude as co-author. No history was rewritten.

## 10. DMG

Verified with the public file on the Mac, without a GitHub login:

- SHA-256 `526ad9c4b2c695570752634e0a65c398bf7b8591d2d1dac00271091161550019` matches.
- The DMG opens and holds the app, the Applications link and a note on how to open it.
- The app inside is version 1.1.0 (42), for Apple silicon and Intel, macOS 14 or later, and the same build as the installed one, which runs.

The first opening of a downloaded copy was done by Arman with 1.1.1: warning, Open Anyway, the app runs.

## 11. Signing and notarization

- The signature is valid and the hardened runtime is on. The certificate is self-signed.
- **The app is not notarized.** This needs a paid Apple developer account. The check of macOS (`spctl`) rejects the app, as expected, so everyone must press Open Anyway once.
- For notarization later: join the Apple Developer Program, sign with a Developer ID, submit with `notarytool`, staple, build a new DMG.

## 12 and 15. Homebrew

```sh
brew install --cask sh-arman/dynamicmac/dynamicmac
```

Verified on the Mac with the public repository: Homebrew asks once whether to trust the app, downloads the release, checks its checksum and installs 1.1.0 (42), the same build as in the DMG. `brew audit --online` and `brew style` find no problems. Removing works, quits the running app and leaves its data.

Arman installed 1.1.1 straight into Applications. An upgrade from 1.1.0 to 1.1.1 passed in a temporary folder. For 1.2.0, `brew style`, `brew audit --online` and `brew fetch` pass, and the update from 1.1.2 is offered.

Not tested: `--zap` with real data.

## 13 and 14. Links

- Releases: https://github.com/sh-arman/DynamicMac/releases
- Newest DMG: https://github.com/sh-arman/DynamicMac/releases/latest/download/DynamicMac.dmg
- Website: https://sh-arman.github.io/DynamicMac/

## 16. Known issues

- WindowServer load while the island moves (R7).
- YouTube controls need a setting in the browser.
- Google has not verified the Gmail sign-in, so at most 100 people can use it.
- Everything marked Open in the functional test report.

## 1.1.1

DynamicMac 1.1.1 (45), published on 26 December 2026, 00:28 New York time: https://github.com/sh-arman/DynamicMac/releases/tag/v1.1.1

- **Verified:** 211 package tests on the Mac and all cloud jobs (run 51901230337). The public DMG has the SHA-256 `b12ea689880f8062ed05a77005d3d58f3db9e1d035b8ecd559e361f2994ce7d1`, the same as the tested file.
- **Verified:** Homebrew installs 1.1.1 and upgrades 1.1.0 to 1.1.1, in a temporary folder. Both copies are identical to the app in the DMG.
- **Verified by Arman on build 43:** Gmail sign-in, YouTube soon after a start, copying, "Copied", no blue frame.
- **Not tested:** Outlook and Gmail through the accounts of macOS, the first opening on another Mac, Homebrew straight into Applications, `--zap`, macOS 14, Intel. Not notarized.

## 1.1.2

DynamicMac 1.1.2 (46), published on 26 December 2026: https://github.com/sh-arman/DynamicMac/releases/tag/v1.1.2

- **Verified:** 214 package tests on the Mac and all cloud jobs (run 51908621510), with a click through the uninstall (run 51909314218). The public DMG has the SHA-256 `858b06cb10dbcafc130f992010ff1cf8eb4bb586329956a79d0545a4448b37c1`, the same as the tested file.
- **Verified with made-up data on a copy with its own bundle ID:** the uninstall leaves only empty folders and an empty settings file. macOS does not let the app move itself to the Trash, so Finder shows it.
- **Not tested:** the uninstall in the real app, turning off the login item, Keep from 1.1.1 to 1.1.2 with a real sign-in, `--zap` with the real names, macOS 14, Intel. Not notarized.

## 1.2.0

DynamicMac 1.2.0 (47), published on 26 December 2026: https://github.com/sh-arman/DynamicMac/releases/tag/v1.2.0. It answers the report that a deleted and newly installed copy was still connected to everything. The cause and everything the app stores are in [PERSISTENCE_AUDIT.md](PERSISTENCE_AUDIT.md).

- **Verified:** 222 package tests on the Mac and the cloud jobs (runs 51916893186 and 51918707389), with a click through Connected Accounts, Reset Everything and Uninstall.
- **Verified with made-up data on a copy with its own bundle ID:** first start, restart, installing again with both answers, a newer build, Reset Everything, uninstall.
- **Verified:** the public DMG is the tested file, SHA-256 `72f0222b717b1802e2ae074f6c0c85042cb5beea908d45b38138a8dc02afca7c`. Bundle ID, entitlements and designated requirement are the same as in 1.1.2.
- **Not tested:** ending the access at Google with a real account, the update from 1.1.2 with real data, turning off a real login item, the uninstall of the real app, macOS 14, Intel. Not notarized.
