# Integration feasibility

Checked on 23 December 2026. "Confirmed" was read on the linked page. "To prove" needs a small test before the milestone depends on it.

## The main consequence

Accounts and online covers need network access. Today the sandbox gives the app none, and the README promises that. If Gmail and Outlook are connected directly, the promise changes to: "The app contacts Google and Microsoft only when you connect them, and has no server of its own."

## Summary

| Service | Best way | Works for | Owner must do | App Store |
| --- | --- | --- | --- | --- |
| Google and Outlook calendars | The calendars already on the Mac | Everyone | Nothing | Fine. Uses the ordinary calendar permission |
| Gmail unread count | Gmail API, `gmail.labels` | Everyone | Google Cloud project | Fine |
| Gmail sender and subject | Gmail API, `gmail.metadata` | 100 people, then Google verification | Same, plus verification for a public release | Fine |
| Outlook mail | Microsoft Graph | Personal accounts. Work accounts depend on the organization | Microsoft app registration | Fine |
| Spotify app | AppleScript | Everyone with the app | Nothing | Unlikely to be approved |
| Spotify Web API | OAuth | 5 people | Spotify Premium and an app registration | Allowed, but not useful for a public app |
| YouTube, YouTube Music, Spotify web in Safari | Safari extension inside the app | Everyone | Paid Apple account | Intended route |
| The same in Chrome | Chrome extension and a local bridge | Everyone | Chrome Web Store account | Bridge to prove |

## Gmail

- Scopes: `gmail.labels` is non-sensitive. `gmail.metadata` and `gmail.readonly` are restricted. [Scope list](https://developers.google.com/workspace/gmail/api/auth/scopes)
- `gmail.labels` is enough to read a label, and a label carries its unread count. [Method](https://developers.google.com/workspace/gmail/api/reference/rest/v1/users.labels/get), [fields](https://developers.google.com/workspace/gmail/api/reference/rest/v1/users.labels)
- Without verification, an app that asks for restricted or sensitive data is limited to 100 users over its whole life, and people see a warning screen. [Unverified apps](https://support.google.com/cloud/answer/7454865)
- Personal use by the owner and people they know is an exception to verification. The yearly paid security assessment applies when data passes through a server. This app would have none, but Google decides. [Restricted scopes](https://developers.google.com/identity/protocols/oauth2/production-readiness/restricted-scope-verification)
- Verification needs a home page, a privacy policy on a domain the owner controls, and a demo video. Google estimates about 6 weeks for restricted data. [FAQ](https://support.google.com/cloud/answer/13463817)
- While the Google project is in Testing, sign-ins expire early, so it should be set to In production even for personal use.
- Push delivery needs a server. The app would ask for changes on an interval, with a longer wait after errors.

## Outlook

- The new Outlook app cannot be scripted. [Marked cancelled, in a public copy of the Microsoft roadmap](https://mc.merill.net/message/RM88537)
- Sign-in without a client secret is supported for desktop apps. [Microsoft](https://learn.microsoft.com/en-us/graph/auth/auth-concepts)
- `Mail.ReadBasic` covers sender, subject and date without the text, and one registration covers personal and work accounts, according to a [third-party guide](https://www.unipile.com/microsoft-graph-oauth-email/). To prove with a real account. I could not read Microsoft's own permission table.
- An organization can require an administrator's approval. The app must say so and not blame the user.
- Connecting a Microsoft account shows that account only, not every mailbox set up in the Outlook app.

## Calendars

Keep reading the Mac's own calendars. macOS signs in to Google and Microsoft, syncs, and tells the app about changes, so there is no polling and no extra review. Separate settings pages for Google and Outlook calendars filter by account. A direct Google Calendar connection would add a scope that needs verification and give nothing new.

Accepted cost: "last synchronization" and "sync interval" belong to macOS for calendars. The page would show the last change received.

## Spotify

- From the December 2026 rules, a personal registration serves [up to 5 users](https://developer.spotify.com/blog/2026-12-08-updates-to-spotify-for-developers). More needs a verified business. Development also [requires Premium](https://developer.spotify.com/blog/2026-02-06-update-on-developer-access-and-platform-security).
- So the desktop app stays on its scripting interface, and the web player goes through the browser extensions. The Web API is not worth building.

## Browsers

**Apple Events, used now.** Works only after a developer setting in each browser. Apple staff say App Review ["rarely approves"](https://developer.apple.com/forums/thread/823455) the entitlement.

**Safari extension.** Ships inside the app. Its page script talks to native code in the extension. The app can [send messages to the extension](https://developer.apple.com/documentation/safariservices/sfsafariapplication/dispatchmessage(withname:toextensionwithidentifier:userinfo:completionhandler:)). Sharing state through an app group is [reported to work](https://developer.apple.com/forums/thread/778297), not promised by Apple. To prove. An app group and a signed extension most likely need a paid team.

**Chrome extension.** Chrome's own bridge, native messaging, needs a file in Chrome's folder, which [a sandboxed app cannot write by itself](https://developer.apple.com/forums/thread/775969). [Format](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging). Two routes to prove, in this order:

1. The user picks Chrome's folder once in an open panel, and the app writes that one file.
2. A connection on this Mac only, protected by a pairing code. Chrome may ask the user for permission.

**Security rules for both.** Only YouTube, YouTube Music and Spotify pages. The extension sends title, artist, cover address, position and state. The app accepts messages only from its own extension's ID, limits their size, and accepts only play, pause, skip and seek in return.

## Token and data rules

OAuth in the system sign-in window with PKCE. Tokens in the Keychain, never in settings, logs or the database. Disconnect revokes the token, then deletes it and the cached data. Message text is never requested. Keychain access for the current ad-hoc signed build is to prove.

## Updates

An App Store build updates through the App Store. A download can compare its version with the newest GitHub release, which needs a public repository. No automatic installation, so no new dependency.
