# Before and after

MacBook Pro 16 inch, M2 Pro, macOS 27.3, on mains power, nobody at the Mac. The measuring build walks through the island and all pages by itself with made-up data. Two runs each, shown as run 1 / run 2. Percent of one core.

## Milestone 2: processor (781438d)

200 of 200 package tests pass.

| Step | CPU before | CPU after | Wakeups/s before | after |
| --- | --- | --- | --- | --- |
| Closed, resting | 0.20 / 0.14 | 0.02 / 0.03 | 0.7 / 0.6 | 0.3 / 0.2 |
| Island open | 0.63 / 0.58 | 0.49 / 0.56 | 2.5 / 2.2 | 2.4 / 3.0 |
| Island opens and closes 20 times | 31.4 / 31.0 | 30.6 / 31.0 | 114 / 113 | 116 / 114 |
| Music and Video | 0.60 / 0.44 | 0.25 / 0.24 | 1.1 / 1.3 | 0.8 / 0.6 |
| Mail | 0.12 / 0.11 | 0.03 / 0.04 | 0.8 / 0.9 | 0.6 / 0.5 |
| Calendar | 0.18 / 0.12 | 0.04 / 0.04 | 0.9 / 0.9 | 0.7 / 0.7 |
| System Monitor | 1.23 / 1.12 | 1.07 / 1.05 | 4.2 / 3.9 | 3.3 / 3.5 |
| 50 page changes | 9.6 / 9.4 | 9.2 / 9.3 | 14.8 / 15.0 | 14.4 / 14.1 |

**Not better:** the island animation, which is milestone 3. System Monitor still stalls when it opens (271 / 158 ms, before 247 / 183).

**Worse:** 6 to 13 MB more memory with the island open, 3 to 10 MB on most pages. Suspected: the new store of app icons kept large pictures. They are drawn small since 5913c18, to be measured.

## Milestone 3: drawing (189f69a, one run)

| Step | Milestone 2 | Milestone 3 |
| --- | --- | --- |
| Island opens and closes 20 times, CPU | 30.6 / 31.0% | 27.3% |
| The same, energy of the app | 173 / 174 mW | 79 mW |
| The same, longest stall | 348 / 349 ms | 224 ms |
| The same, WindowServer | 44.4 / 45.2% | 44.6% |
| Clipboard, WindowServer | 10.9 / 11.0% | 8.1% |
| Calculator, WindowServer | 10.8 / 10.7% | 8.4% |
| Closed after all pages, memory | 99 / 94 MB | 77 MB |

**Goal missed:** half the processor time and half the WindowServer load. Which part of the island causes them is being tested.

**Worse:** the app's own graphics time during the movement, about 1.0 to 1.5 ms per second. Music and Video 0.25 to 0.42% CPU in this one run, to be repeated.
