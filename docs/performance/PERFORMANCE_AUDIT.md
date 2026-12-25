# Performance audit

24 December 2026, build 28 (`082794d`), MacBook Pro M2 Pro, macOS 27.3, mains power. 100% is one processor core.
Each finding says **measured**, **seen in code** or **suspected**. Older numbers name their build. Nothing in the app was changed for the baseline.

**In short:** at rest the app is cheap. It is expensive when it moves: opening and closing the island uses 31% of a core and makes macOS itself use another 45%. The Mac's heat during the measured hour did not come from DynamicMac (0.9 mW).

## How it was measured

1. **The installed app, 60 minutes**, a reading every 10 s from `proc_pid_rusage`, the graphics driver's own counters and `ps`. Nobody used the Mac, so this is one state only.
2. **A walk through the app on made-up data**, two runs. The same code compiled with `-DMEASURE` opens each page by itself and prints what it costs (`AppShell/Measurement.swift`). It is not in the app people get. The same walk is repeated after each milestone.
3. Samples of what the app was doing (`sample`), and `heap`, `footprint`, `leaks`.

## Baseline

The installed app, 359 readings, main window closed, no video:

| Value | Result |
| --- | --- |
| Processor | mean 0.89%, median 0.86%, 95th percentile 1.16% |
| Wakeups | 4.4 per second |
| Energy | 0.9 mW |
| Memory | 128 MB, 128 MB after an hour, highest 132 MB (198 MB since launch) |
| Disk | 0.57 MB read, nothing written |
| WindowServer / whole graphics | 3.3% / 1.5% |

The walk (run 1 / run 2):

| Step | Processor % | Wakeups per s | mW | Memory MB | Longest stall ms | WindowServer % | Graphics % |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Closed, resting | 0.20 / 0.14 | 0.7 / 0.6 | 0.4 / 0.3 | 56 / 57 | 23 / 20 | 5.3 / 4.2 | 0.1 / 0.1 |
| Island open | 0.63 / 0.58 | 2.5 / 2.2 | 1.5 / 1.1 | 79 / 82 | 25 / 57 | 3.1 / 3.1 | 0.4 / 0.4 |
| **Island opens and closes 20 times** | **31.4 / 31.0** | 114 / 113 | 185 / 172 | 72 / 73 | **260 / 368** | **44.8 / 44.6** | 19.8 / 18.3 |
| Dashboard | 0.66 / 0.60 | 3.3 / 3.2 | 1.4 / 1.1 | 79 / 81 | 49 / 39 | 3.0 / 3.1 | 1.6 / 2.0 |
| Calendar, Mail, Tray, Notes, Cleaner, Settings | 0.1 to 0.2 | about 0.9 | 0.1 to 0.3 | 81 to 94 | 7 to 9 | 2.5 to 2.9 | 0.9 to 1.4 |
| Music and Video | 0.60 / 0.44 | 1.1 / 1.3 | 1.9 / 1.1 | 83 / 80 | 9 / 9 | 2.7 / 2.7 | 1.5 / 1.4 |
| **Clipboard** | 0.17 / 0.10 | 0.9 / 0.9 | 0.3 / 0.2 | 85 / 85 | 8 / 8 | **9.6 / 9.7** | **7.7 / 7.2** |
| **Calculator** | 0.23 / 0.26 | 0.8 / 0.9 | 2.0 / 0.8 | 87 / 87 | 12 / 6 | **9.5 / 9.8** | **8.0 / 7.0** |
| System Monitor | 1.23 / 1.12 | 4.2 / 3.9 | 4.9 / 4.2 | 92 / 91 | **247 / 183** | 3.3 / 3.2 | 3.3 / 1.7 |
| 50 page changes | 9.6 / 9.4 | 14.8 / 15.0 | 80 / 82 | 101 / 100 | 76 / 79 | 11.2 / 11.3 | 30.9 / 30.6 |
| Closed again, after all | 0.20 / 0.14 | 0.8 / 0.8 | 0.5 / 0.4 | 90 / 91 | 17 / 12 | 1.9 / 1.8 | 0.0 / 0.0 |

Start: 1124 ms the first time, 393 ms the second. Page change: median 39 / 37 ms.

## Findings, largest first

| # | Finding | Evidence | Where |
| --- | --- | --- | --- |
| 1 | The island is worked out and drawn again for each picture of its animation | measured | [CPU and GPU](CPU_GPU_ANALYSIS.md), G1 |
| 2 | A blinking text cursor makes macOS put the whole see-through window together again | load measured, cause suspected | G2 |
| 3 | Everything playing with a visible window: 10 to 12% in builds 24 and 25 | measured in old builds, not in 28 | G3 |
| 4 | Endless questions while nothing plays | seen in code, visible in samples | C1 |
| 5 | The page System Monitor stops the app for up to 0.25 s | measured | C2 |
| 6 | The app wakes up for each movement of a mouse drag anywhere | seen in code, cost not measured | C3 |
| 7 | One timer object stays behind every 3 s | measured, cause suspected | [Memory](MEMORY_LEAK_ANALYSIS.md), M1 |
| 8 | Memory does not go back after pages were visited: 56 to 90 MB | measured | M2 |
| 9 | Numbers are read for a graph nobody looks at | seen in code | C4 |

## Not measured yet

A video with the window open on build 28, the Mac on battery, Mail and Calendar with real accounts, sleep and wake, and hours of real use. The burst of 12 to 27% after the last install did not come back in the hour. Opening the island often costs that much, so it may have been that. This is not proven.
