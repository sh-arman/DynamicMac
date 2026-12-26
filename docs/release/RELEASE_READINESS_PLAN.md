# Release readiness plan

This plan of 25 December 2026 is done. What came out of it is in [FINAL_RELEASE_REPORT.md](FINAL_RELEASE_REPORT.md).

Version 1.0.0. In this order, each step after the one before it has passed.

| Step | Done when | Waits for |
| --- | --- | --- |
| 1. Performance | R6 is fixed and measured. R7 is better, or its cause is known and written down | Free time on the Mac |
| 2. Functional test | `FUNCTIONAL_TEST_REPORT.md` has a true result for every feature | Some checks need Arman: accounts, permissions, looks |
| 3. Bugs | R1 to R5 are fixed, each with a test where one is possible | |
| 4. Cleanup | The plan is carried out and all tests pass | |
| 5. Documents | README, install, contributing, security, changes, release notes | Screenshots with made-up data |
| 6. Commits | New commits carry Arman's name and address | Done |
| 7. Release build | 1.0.0, signed, checked with `codesign` | |
| 8. DMG | Opens, copies and starts from a clean place. Checksum written down | |
| 9. Homebrew | The cask passes `brew audit` and installs from the real address | Public repository, public tap |
| 10. GitHub release | Tag, DMG and checksum are online | Arman's yes to publish |
| 11. Last check | The downloaded file is the tested one. Install, start, remove | |

## Decided on 25 December 2026

1. Arman switches the repository to public when the release is ready. The whole history was searched again for keys, home folder paths, mail addresses and personal pictures. It holds only made-up test strings and the two addresses that the About page shows on purpose.
2. New commits carry Arman's name and address. Older ones keep the author they have.

## Signing

There is no paid Apple account, so the DMG is signed with the certificate "DynamicMac Signing" from Arman's Mac. That keeps permissions across updates. It is not known to Apple, so Gatekeeper warns, and `docs/INSTALL.md` explains the way past it. With an account later: sign with Developer ID, send the DMG to `notarytool`, then `stapler staple`.

## Risks

| Risk | Answer |
| --- | --- |
| People stop at the warning of macOS | A short guide on the release page and in the DMG |
| A damaged or exchanged download | SHA-256 on the release page and in the cask |
| Losing the signing certificate means users have to allow everything again | Arman should keep a safe copy, outside the repository |
| More than 100 people sign in to Gmail | Verification by Google. Said openly in the README |
