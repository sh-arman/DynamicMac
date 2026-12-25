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

## 1.0.0 against 1.1.0 (637caf7 and 1a4c03b)

A made-up song with a long title and the island open. The graphics chip is not corrected for its clock speed.

| | 1.0.0 | 1.1.0 |
| --- | --- | --- |
| Island open 60 s, graphics chip | 28.3 / 14.3% | 2.1 / 2.1% |
| The same, WindowServer | 14.0 / 7.5% | 6.6 / 6.5% |
| The same, CPU of the app | 0.67 / 0.72% | 1.07 / 1.08% |
| The same, wakeups/s | 3.5 / 3.3 | 3.3 / 3.1 |
| Island opens and closes 20 times, CPU | 31.7 / 31.5% | 30.6 / 30.5% |
| The same, energy of the app | 199 / 192 mW | 146 / 143 mW |
| The same, graphics chip | 26.7 / 29.4% | 18.4 / 19.4% |
| The same, longest stall | 66 / 63 ms | 69 / 65 ms |

Something else was drawing during the first run of 1.0.0, so compare with its second run.

**Better:** the graphics chip while a song plays. The title now scrolls once, and the bars jump together three times a second.

**Worse:** the CPU share of the app while a song plays.

### After keeping the places of the cards (3e6733d)

| Island open 60 s with a song | 1.0.0 | 1a4c03b | 3e6733d |
| --- | --- | --- | --- |
| CPU of the app | 0.71 / 0.72% | 1.11 / 1.11% | 1.01 / 1.02% |
| Instructions, million/s | 11.2 / 10.8 | 12.2 / 12.0 | 9.2 / 9.2 |
| Energy of the app | 1.36 / 1.41 mW | 1.57 / 1.52 mW | 1.27 / 1.19 mW |

The app now does about 16% less work and uses about 11% less energy than 1.0.0, but its share of processor time is higher, because each instruction takes longer. The reason is not proven. A share of time says less here than instructions and energy.

| Without a song | Build 34 | 3e6733d |
| --- | --- | --- |
| Island open, CPU | 0.39 / 0.43% | 0.35 / 0.36% |
| Island open, graphics chip | 2.2 / 2.4% | 0.6 / 0.4% |
| Opens and closes 20 times, CPU | 26.5 / 26.6% | 24.0 / 24.1% |
| The same, energy of the app | 84 / 91 mW | 65 / 63 mW |

**Memory:** opening and closing the island 20, 40 and 80 times leaves 127,756, 127,759 and 127,797 small blocks, and `leaks` finds none. A song and the pages were not part of this check.

**Still open:** WindowServer stays at about 45% while the island moves, even when the island is empty. So the cards are not the cause.
