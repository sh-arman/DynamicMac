# What DynamicMac leaves on a Mac

Audit of 26 December 2026, for the report that a deleted and newly installed DynamicMac still had its accounts, connections and permissions. Nothing was deleted during the audit. It used the source code, the folders in `~/Library` and the macOS log of the Mac where it happened. The content of the data folder, the Keychain entries and the login item list were not opened.

## The cause

Three things together, none of them a failed deletion:

1. **The data was still there.** The app was moved to the Trash in Finder. macOS then removes only the app. Its data folder in `~/Library/Containers` was created on 23 December and survived every installation since.
2. **The new copy was the same build.** macOS gives a saved sign-in to the build that saved it. The DMG held exactly the build that had saved the Gmail key a few minutes earlier, so macOS asked nothing.
3. **Mail, calendar and players connected without a click.** Up to 1.1.2 DynamicMac used them as soon as macOS allowed it, and macOS remembers its permissions after the app is gone. This happened on an empty data folder too. **This was a mistake of the app**, and 1.2.0 changes it.

macOS tells an app nothing when it is deleted, so no app can clean up at that moment. "Uninstall DynamicMac…", in the app since 1.1.2, does it before.

## What is stored, and where

`<data>` is `~/Library/Containers/io.github.sh-arman.DynamicMac/Data`, the folder macOS gives to an app in the sandbox. "Deletion" means moving the app to the Trash in Finder.

| Location | Type | Credentials or personal data? | Survives deletion? | Can DynamicMac remove it? | Controlled by macOS? |
| --- | --- | --- | --- | --- | --- |
| `<data>/Library/Application Support/DynamicMac` | Database, its log and backup, pictures of clips: history, notes, tray | Personal data | Yes | Yes | No |
| `<data>/Library/Preferences` | Settings, layout, names of connected accounts, which build saved a key, calculator results, access to chosen folders | Mail addresses, no credentials | Yes | Yes. macOS may leave an empty file | No |
| `<data>/Library/Caches`, `HTTPStorages`, `WebKit`, `Saved Application State`, `<data>/tmp` | Caches and window state of macOS. The requests to Google keep no cache and no cookies | No | Yes | Yes | Partly |
| The container itself, and `~/Library/Application Scripts/io.github.sh-arman.DynamicMac` | Empty folders | No | Yes | No | Yes |
| Login Keychain, "DynamicMac Accounts" | One refresh key for each Gmail account and build | **Credential** | Yes | Its own. Not that of an earlier build, because macOS refuses | The access to it |
| Memory | Mail, events, titles, passes to Google that end after an hour | Personal data | No | Gone when the app quits | No |
| Login item | Open at login | No | Until macOS notices that the app is gone | Yes | Yes |
| Permissions (TCC) | See below | No | Yes | No, on purpose | Yes |
| Google's list of connected apps | The access of DynamicMac | Yes, at Google | Yes | It asks Google to end it. Google answers whether that worked | No |
| macOS log | Technical messages, without content | No | Until macOS removes them | No | Yes |

Looked for and not found: group containers, files in `~/Library/Application Support`, `Caches`, `HTTPStorages`, `WebKit` or `Saved Application State`, launch agents and daemons, helper processes, background tasks, crash reports. DynamicMac sends no macOS notifications (its notices are its own), so it has no entry there either.

Up to version 0.3 a Chrome extension could be set up. It wrote one small file into a folder the user chose, and is gone since 1.0.

## Which services there are

| Service | How it connects | Account or key in DynamicMac |
| --- | --- | --- |
| Gmail and Google Calendar | OAuth on Google's page, one sign-in for both | Refresh key in the Keychain |
| Outlook | Not available in the app. Through Apple Mail and Apple Calendar | None |
| Apple Calendar | Calendars permission | None. The accounts belong to macOS |
| Apple Mail | Automation permission, while Mail is open | None |
| Music, Spotify | Automation permission | None |
| **YouTube**, YouTube Music | Automation permission for Safari or Chrome. DynamicMac reads the open tab | **None. There is no YouTube sign-in and no token to cancel** |

## Permissions

DynamicMac asks for these only when you use the feature: Calendars, Automation (one for each app), Accessibility (pasting for you), Screen Recording (screenshots and text from the screen), and on new systems reading the clipboard.

macOS stores the answers itself, together with the bundle ID and the signature of the app. They stay after the app is deleted, so that you don't answer again after a new installation. No app may remove them, and DynamicMac does not try. **A permission that is still there does not mean that data was left behind.** Take one back in System Settings, Privacy & Security, or all at once with Apple's own command `tccutil reset All io.github.sh-arman.DynamicMac` in Terminal.

A permission alone connects nothing any more, and a switch in DynamicMac alone does not either. The page Connected Accounts shows "Connected" only when both are there and the service answered. When you take a permission back, the page says "Not allowed in System Settings".

The bundle ID `io.github.sh-arman.DynamicMac` and the certificate "DynamicMac Signing" stay the same in every version, so that an update keeps the permissions. They were not changed to make macOS ask again.

## What 1.2.0 does

| When | What happens |
| --- | --- |
| First start on new data | Nothing is connected. Each service has its own Connect button, and macOS asks only then |
| Update with Homebrew, or a newer version by hand | Everything is kept, without a question |
| The same or an older version was installed again, or the data is from 1.1.2 or before | DynamicMac asks once, before it connects to anything: Continue with My Data, or Start Fresh |
| The data was deleted by hand, but not the Keychain | The key of the same build is deleted, and Google is asked to end the access |
| Disconnect | Reading stops at once, and memory is cleared. Gmail: the key is deleted and Google is asked to end the access |
| Reset Settings | Only looks, layout and behavior. Data, accounts and connections stay |
| Reset Everything | Data, settings, sign-ins, connections and the login item, then the welcome screen |
| Uninstall DynamicMac | The same, then Finder shows the app |

If Google does not confirm, DynamicMac says so and leads to [Google's page of connected apps](https://myaccount.google.com/connections). It never reports an access as ended without that answer.

An update by hand to a newer version and a deleted app that is replaced by a newer one look the same to an app. DynamicMac keeps the data then. Use Uninstall first if you want it gone.

## How a copy is recognized

DynamicMac remembers its build number and the number macOS gave the folder of the app. Checked on macOS 27.3: it stays the same after a restart, after `brew upgrade` (Homebrew changes the content of the folder) and after moving the app. It is new after deleting the app and copying it again. Replacing the app in Finder was not tried.

## What was tested

On 26 December 2026, on macOS 27.3, with a copy of build 47 that had another bundle ID and only made-up data:

| Test | Result |
| --- | --- |
| First start | No question, nothing connected. macOS logged only status lookups and no permission request in the first minute |
| Restart | No question |
| Same build deleted and copied again, Continue | Asked before calendar or mail were looked at. Settings and a note stayed. The next start asked nothing |
| The same, Start Fresh | Settings and the note were gone, new database, welcome screen |
| A newer build in a new place | No question, data kept |
| Reset Everything | The app quit, one new copy started by itself with the welcome screen and a new database |
| Uninstall | Only empty folders and an empty settings file were left |

The questions, the pages and the buttons were clicked through on a cloud Mac. The answers of Google, keys left in the Keychain, a damaged database and the states of a permission are covered by package tests with made-up answers.

**Not tested:** ending the access at Google with a real account, turning off a real login item, Replace in Finder, the uninstall of the real app with real data, macOS 14 and Intel.
