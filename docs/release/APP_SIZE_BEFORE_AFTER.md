# App size, before and after

Universal release builds, measured on Arman's Mac, December 2026.

| | Size |
| --- | --- |
| Before, build 28 | 39.7 MB |
| Build 30 | 16.8 MB |
| **1.0.0 (31)** | **16.6 MB, 58% less** |
| Download, DMG of 1.0.0 (31), trial build | 7.2 MB |
| 1.1.0 (42) | 17.1 MB |
| Download, DMG of 1.1.0 (42) | 7.4 MB |

What the 16.6 MB of 1.0.0 are:

| Part | Size |
| --- | --- |
| Program for Intel | 8.2 MB |
| Program for Apple silicon | 8.0 MB |
| Pictures and colors | 0.3 MB |
| Icon file, texts, signature | under 0.1 MB |

What made the difference:

| Change | Effect |
| --- | --- |
| Names for debugging are kept in a separate file instead of the app, and code that is never called is dropped | 39.7 to 16.8 MB |
| The unreachable Chrome extension and its helper are gone | about 0.2 MB, together with small fixes |

Compiling for size would bring the app to 14.1 MB. It is not used: its effect on the speed of the island and the search is not measured, and the download is small already.
