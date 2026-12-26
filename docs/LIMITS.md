# What DynamicMac cannot do, and why

Each line is a limit of macOS, of a provider, or of this version. The app says the same where the feature is.

| Area | Limit | Why |
| --- | --- | --- |
| Media | No list of everything that plays | macOS has no public way to read it. Only Music, Spotify and YouTube pages in Chrome and Safari are asked |
| Chrome | Title and picture without any setup. Pause, skip and time need one item in Chrome's own menu | No app can turn it on for the user. macOS closed its general media information to ordinary apps in 15.4 |
| Media keys | Not used | Since macOS 27.3 an app that presses keys needs a permission for the whole Mac, with strong warnings |
| Safari | A setting in its Developer menu before the controls work | An extension needs a paid Apple developer account |
| YouTube | "Previous" starts a single video over | A single video has no previous one |
| Spotify | No cover | Spotify offers it only online, and the app goes online only for mail, calendars and the pictures of YouTube videos |
| Gmail | Search covers the newest messages, not the whole mailbox | The smallest permission, without the text of messages, does not allow a search at Google |
| Gmail | Google shows a warning page at sign-in, and only test users can sign in at first | The app is not verified by Google |
| Outlook | No sign-in in the app itself. The free way goes through macOS: add the account as Microsoft Exchange in Internet Accounts, then connect Apple Mail or Apple Calendar | The app has no registration with Microsoft. The code for it is there and tested against made-up answers only |
| Apple Mail | Read only while Mail is open, 25 messages at a time as you scroll | The scripts of Mail are the only public way, and a longer list takes too long |
| Gmail, Outlook | No first words of a message, only sender and subject | The app asks for the smallest permission, which does not include the text |
| Apple Mail | "Important" means flagged | Mail has no other mark |
| Google and Outlook calendars | Events are shown, not changed | Changing them needs a wider permission. Add the account to macOS to change its events here |
| Google and Outlook calendars | Only the main calendar, without guests and descriptions | The least that is needed is asked for |
| Calendar on this Mac | Guests are shown, not invited, and events with guests are changed in the Calendar app | EventKit cannot add guests, and a change would write to them |
| Repeats | Rules with several days, or a number of times, are kept but not offered | They are made in the Calendar app |
| System monitor | No graphics load, no temperature in degrees | No public way to read them. macOS tells only a heat level |
| System monitor | Helper processes, such as browser tabs, are not in the list of apps | The sandbox hides them |
| Cleaner | Only folders you allow, only to the Trash | On purpose |
| Opening the app | macOS warns the first time | The app is not notarized, which needs a paid Apple developer account. See [INSTALL.md](INSTALL.md) |
| Heat and battery | No claim | Only processor time and energy were measured, in [docs/performance](performance) |
| Deleting the app | An app that is moved to the Trash in Finder leaves its data and permissions | macOS tells the app nothing. Use Uninstall DynamicMac under Settings, Advanced, first |
| Uninstall and reset | Permissions stay in System Settings, and Finder has to move the app to the Trash | Only macOS changes its permissions, and the sandbox does not let an app delete itself |
| Installed again | A newer version after a deleted one keeps the earlier data without a question | To an app it looks like an update |
