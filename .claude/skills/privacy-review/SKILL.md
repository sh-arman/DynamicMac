---
name: privacy-review
description: Checklist for changes that touch clipboard data, files, logs, permissions or network. Use before merging any such change in DynamicMac.
---
# Privacy review

Trace the data from the system API to memory, disk, logs, screen and network. Then check:

- Type markers such as `org.nspasteboard.ConcealedType` and `TransientType` are checked before content is read.
- Pause, ignored apps and size limits apply before anything is saved.
- Deleting a clip removes its row, search entry, thumbnail and files.
- Logs, errors, test fixtures and screenshots contain no user content.
- Previews load nothing from the network. Links open only on a click and only for web and mail addresses.
- The feature asks for the narrowest permission, at the moment of use, and works sensibly without it.
- New network access is off by default and described to the user.

Detection of secrets is never complete. Do not describe it as a guarantee.
