# App size

Release build, universal (Apple silicon and Intel), measured on Arman's Mac.

| | Size |
| --- | --- |
| Build 28 | 39.7 MB |
| Build 30 | 16.8 MB, 58% less |

**What helped:** the list of names for debugging is no longer shipped inside the app, and code that is never called is dropped. A copy of the list is kept for reading crash reports.

**What is left:** 8.1 MB of code for Apple silicon, 8.2 MB for Intel, 0.3 MB of pictures. Nothing else is above 0.1 MB.

| Idea | Saves | Decision |
| --- | --- | --- |
| Remove the Chrome extension | Little, below 0.3 MB (estimate) | Yes, it cannot be reached any more |
| Compile for size (`-Osize`) | 2.6 MB, measured | Only if the island and the search are not slower. To be measured |
| Leave out Intel | About 8 MB | No. It would shut out Macs that macOS 14 and 15 support |
| Smaller icon files | Below 0.3 MB | No. The largest ones are what Finder shows |
| Replace GRDB | Unknown | No. It carries the search and the safe upgrades |

The DMG is compressed, so the download will be smaller than the app. Its size goes into `APP_SIZE_BEFORE_AFTER.md` once it exists.
