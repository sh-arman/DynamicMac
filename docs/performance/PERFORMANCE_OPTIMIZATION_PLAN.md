# Optimization plan

No new features and no redesign. After each milestone: tests, a release build, the walk of the baseline, and the numbers go into `PERFORMANCE_BEFORE_AFTER.md`. What does not help is taken back.

| Milestone | Work | Goal |
| --- | --- | --- |
| 1 | Audit and baseline | Done |
| 2 | C1 sound tells instead of asking, C2 app list off the main thread, C3 drags, C4 no unseen readings, C5 clipboard, M1 timers | Resting: half the wakeups. System Monitor: no stall over 50 ms |
| 3 | G1 island animation, G2 glass only behind the sidebar, then G3 | Island movement: half the processor time and WindowServer load. Clipboard page like the other pages |
| 4 | M2 less memory after closing, M3 check | Steady over 60 minutes, under 80 MB after closing in the walk |
| 5 | B2 battery, B3 nobody there, B4 network, one Low Power Mode switch that does all of it | Unit tests for each pace |
| 6 | The same measurements again, an hour of real use, a video, regression tests | `PERFORMANCE_BEFORE_AFTER.md` |

**Kept on purpose:** the clipboard check, because macOS has no notice for a copy. The spring of the island. All integrations.

**Risks:** the sound notice does not cover silent videos, so a slow look stays. The solid page background is a small visible change. Older macOS versions (14, 15) can't be measured on this Mac.
