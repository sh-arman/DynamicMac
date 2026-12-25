# Memory

Build 28. `leaks` reports 0 leaks, but it warns that it can only look at a part of a signed app.

| State | Memory |
| --- | --- |
| Test data, closed, just started | 56 MB |
| Island open | 80 MB |
| After every page, closed again for a minute | 90 MB |
| Installed app, after 1 h 45 min, over the next hour | 128 MB, steady, peak 198 MB |
| Build 20, 54 minutes | 285 MB, peak 409 MB. Not seen since the text recognition fix in build 23 |

Of the 128 MB: 68 MB small objects (46 MB in use, the rest is gaps), 24 MB graphics memory, 10 MB Core Animation.

## M1. Timer objects that stay

- **Measured:** 1,410, 1,450 and 1,467 `dispatch_source_t` within 3 minutes with nobody at the Mac, about one more every 3 s.
- **Root cause (measured in a small program):** a `Task.sleep` that is **cancelled** keeps its timer until its time would have been over. 500 cancelled sleeps of 25 s left 500 timers, all gone 30 s later. 500 finished ones left none. `SystemDroplet.watch` slept for an hour at a time and was cancelled with each view that went away. Why build 28 made one every 3 s with nobody there is not proven. The double Home (G1) is a likely reason.
- **Fix:** wait for the end of the task without a timer (`Task.waitForCancellation`). Home is built once.
- **Expected:** the number stays the same over an hour. A single one is small, so this saves little memory, but it never stops growing.

## M2. Memory after a visit

- **Measured:** 56 MB before, 90 MB after all pages, and the second round of pages added little (101 to 90 MB).
- **Root cause (suspected):** what SwiftUI and macOS keep for reuse, pictures of clips (limit 24 MB), and gaps between small objects.
- **Fix:** a smaller limit, pictures released when the window closes and when macOS asks for memory, and unused memory given back.
- **Expected:** 10 to 25 MB less after closing.

## M3. Text recognition

- **Measured:** 820 result objects of Apple's text recognition stay in the installed app. The number did not grow in the hour.
- **Root cause:** they belong to Apple's framework, made when a copied picture is read. Build 23 already frees each picture at once.
- **Fix:** none now. Look again after 50 pictures: the number must not grow with each one.

## Looked at and fine

- The history loads 40 clips in the island and 300 in the window, never all. Full contents are read only for the chosen clip.
- Mail keeps the 25 newest messages per account, not the inbox. The calendar keeps the days on show.
- The list of system readings stops at 200 entries, compiled scripts at 40, remembered mail numbers at 2,000.
- Observers and tasks end in `stop()`. Services live as long as the app, on purpose.
