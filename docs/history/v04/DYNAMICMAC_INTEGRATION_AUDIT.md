# DynamicMac: integration audit

23 December 2026, build 20. What the brief asks for, against what exists. **Works** means tested, **written** means it has code and tests but never met the real service, **missing** means it has no code.

## Mail

| Wish | State |
| --- | --- |
| Apple Mail: unread count, sender, subject, date, new mail notice, choice of accounts | Works, while the Mail app is open |
| Gmail and Outlook: sign-in, several accounts, unread count, sender, subject, notices, sign out, renewal of expired keys, Keychain | Written. **Never tried with a real account**, and hidden |
| Connection center with three providers and their state | Partial: hidden parts look like missing parts |
| Reconnect, choice of accounts, how often to check, notices for each account | Written |
| Important mail | Missing. Gmail has a label for it, Outlook a field. Mail has flags only |
| Page with all inboxes, filters, recent messages, search | Missing: there is only a card |

### I1. Gmail and Outlook do not appear

- **Root cause:** Google and Microsoft answer only apps that they know. The app's creator registers once and gets a client ID, which is not a secret. In build 21 `OnlineProvider.clientID` is empty for both, and `OnlineAccountsSection` hides a provider without one.
- **Since then:** the owner registered the app with Google and sent the ID. Google's sign-in server knows it and asks for no secret. It is in the code and appears with the next build. A real sign-in has not been tried. Microsoft's ID is still missing.
- **Files:** `OnlineClient.swift`, `ConnectionOptions.swift`.
- **Now:** the Mail page speaks of Gmail and Outlook but offers only Apple Mail.
- **Expected:** all three are listed, each with its true state.
- **Fix:** always list them. Without a client ID the state is "Not ready in this version", with the working way beside it: add the account to the Mac under Internet Accounts, then Apple Mail and Calendar show it. No Connect button that cannot work.
- **Performance:** none. **Test:** unit tests for each state, then a real sign-in with real accounts. Until that happened, the app must not claim that it works.

What registering takes, checked today:

- **Google:** free. While the project is in testing, only [named test users can sign in, at most 100, and must do so again every 7 days](https://support.google.com/cloud/answer/15549945?hl=en). After "Publish app" anyone can sign in, but without Google's review they [see a warning first, and the project can take only 100 new users in its lifetime](https://support.google.com/cloud/answer/7454865). The 7-day limit is described only for testing. More users need Google's review, and Gmail data counts as restricted, which can bring a [yearly security assessment](https://support.google.com/cloud/answer/13463817). The page does not say whether an app without a server is spared.
- **Microsoft:** the registration [asks for an Azure account with an active subscription](https://learn.microsoft.com/entra/identity-platform/quickstart-register-app). Personal accounts [can no longer register apps without a directory](https://learn.microsoft.com/en-us/answers/questions/1663127/question-regarding-notification-about-being-requir). A university account may be allowed to, which only the university can say.

### I2. Apple Mail shows nothing while Mail is closed

- **Root cause:** Mail has no public interface for other apps except its scripts, and a script to a closed app would open it.
- **Files:** `MailDroplet.swift`, `Automation.swift`.
- **Now:** "The Mail app is closed" with a button to open it.
- **Expected:** the same, but stated as a limit of macOS beside the switch.
- **Fix:** say on the page what is available (unread count, sender, subject, date), what needs permission (Automation), and what is not possible (mail while Mail is closed, the Outlook app).
- **Performance:** a look at Mail costs one script. See the performance audit. **Test:** by hand with Mail open and closed.

## Calendar

| Wish | State |
| --- | --- |
| Apple Calendar through EventKit, with every account that macOS syncs, also Google and Outlook | Works |
| Day, week, month and agenda, search, details, colors, choice of calendars, all-day events | Works |
| Create, edit, delete, also in a series (this one, or this and later ones) | Works. Run once on a cloud Mac with a sample event |
| Join button for Meet, Teams and Zoom, reminder, countdown beside the notch | Works |
| No event twice when two sources have it, no change without a click | Works |
| Google and Outlook calendars by direct sign-in | Written, hidden for the reason in I1, read only |
| Repeat rule when creating, reminder of an event, time zone, guests | Missing |
| Create and edit in Google and Outlook by direct sign-in | Missing. Needs wider permission at both |
| Provider and account filter | Partial: by calendar |

### I3. The calendar asks to connect again

- **Root cause:** macOS ties a permission to the app's signature. Builds before 19 had a new one each time. Since build 19 it stays the same, but the calendar has to be allowed once more.
- **Files:** none. `CalendarDroplet.requestAccess` is right.
- **Now:** the card says "Connect". **Expected:** allowed once, then kept.
- **Fix:** press Connect once. The next update shows whether macOS keeps it.
- **Performance:** none. **Test:** the next signed update.

## YouTube, Music and Spotify

| Wish | State |
| --- | --- |
| Apple Music and Spotify: title, artist, position, pause, skip, seek | Works. Music also with cover |
| Chrome: title of the page | Works |
| Chrome with the extension: channel, picture, position, pause, skip, seek, several tabs, closed tabs, reconnect | Works in a test browser. **Not yet in the owner's Chrome** |
| Safari: everything, after a setting in its Developer menu | Works by design, not seen by a person |
| Volume | Missing. The page's own volume could be set through the extension |
| macOS Now Playing | Not possible: Apple offers no public way to read what other apps play. The private one (MediaRemote) is out by the project's rules, and by the brief |

### I4. YouTube shows no picture and no controls

- **Root cause:** without its extension, Chrome tells other apps only the titles of tabs. The three steps under Settings › YouTube are not done: the page says "Not set up". So there is no fault in the player, but the way to it is too hard.
- **Files:** `ConnectionOptions.swift` (`ChromeSetup`), `ChromeLink.swift`, `MusicDroplet.swift`.
- **Now:** the card shows a large Chrome icon in place of the video and a button that only opens settings. A green check says "Titles can be read", which looks like success.
- **Expected:** a plain "Playing in Chrome" with the title, and one button that goes through the setup without leaving the user alone.
- **Why it cannot be a single click:** Chrome lets no app install an extension. Outside the Chrome Web Store that takes Developer mode and a folder.
- **Fix now:** one button "Set up YouTube". It opens the save panel, then Chrome's extensions page, and the island stays open with the folder to drag and the one switch to turn on. Each step ticks itself off. The state is orange, not green, until the extension answers.
- **Fix later:** put the extension in the Chrome Web Store ([one-time registration fee](https://developer.chrome.com/docs/webstore/register)). Then it is "Add to Chrome", with no Developer mode.
- **Performance:** good. With the extension the app no longer asks Chrome for all its tabs every 2 seconds.
- **Test:** the owner's Chrome with a real video: title, channel, picture, pause, skip, seek, second tab, closed tab, Chrome quit.

### I5. Safari needs a setting or a paid account

- **Root cause:** Safari accepts an extension only from a paid developer account. Without one, a setting for unsigned extensions has to be turned on [again after each start of Safari](https://developer.apple.com/documentation/safariservices/running-your-safari-web-extension.md).
- **Now and expected:** the present way through the Developer menu stays until there is an account.
- **Files:** `MediaSource.swift`. **Fix:** none for now, stated on the page.
- **Performance:** one script every few seconds while Safari has sound. **Test:** by hand.

## System monitor

Processor, memory, pressure, disk use and activity, network, battery, heat and busiest apps work, from one service. Missing: graphics load. macOS has no documented way to read it for the whole Mac, so it will be left out and said so. Temperatures in degrees are left out for the same reason.
