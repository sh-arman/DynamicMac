# Security

## Reporting a problem

Please report it privately with **Report a vulnerability** on the Security tab of this repository, not in a public issue. Describe the steps and the version. Do not include real clipboard content, passwords or tokens. This is a project of one person, so an answer can take some days.

Only the latest release gets fixes.

## How the app protects your data

- It runs in the App Sandbox and opens no port.
- Copies that an app marks as private are not read. Text that looks like a key or a card number is skipped.
- The history is a database in the app's own container. The app does not encrypt it. FileVault protects it while the Mac is off.
- Sign-in keys are in the Keychain only. Signing in uses the system's sign-in window with PKCE. The Google client ID in the source is public by design and is not a secret.
- Requests go only to Google, Microsoft and YouTube's picture server, over HTTPS, without cookies and without following redirects.
- The cleaner looks only in folders you allow, and moves files to the Trash after you confirm.

## What to know

- Releases are signed with the developer's own certificate and are not notarized by Apple. Compare the SHA-256 checksum with the one on the release page.
- An ordinary password copied as plain text looks like any other text and can be saved. Pause the history, or add the app to the ignored list.
