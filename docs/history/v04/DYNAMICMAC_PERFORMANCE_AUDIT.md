# DynamicMac: performance audit

23 December 2026. Measured on the owner's MacBook Pro (M2 Pro, macOS 27.3, one display up to 120 Hz). 100% means one processor core. Nothing was changed in the code for these numbers. **It is not claimed that the heat is fixed.**

## Baseline

**In short:** with no sound playing, DynamicMac made no measurable difference. Chrome was the largest load, and macOS worked hard after each install of a new build. The cases that may matter most, a playing video and the island held open, are not measured yet.

With and without the app, 60 s each, 17:15 to 17:20, build 21, no sound, the owner using the Mac:

| Round | Graphics | WindowServer | DynamicMac | Chrome | Claude | Mac in use |
| --- | --- | --- | --- | --- | --- | --- |
| With, 1 | 7.2% | 19.7% | 1.3% | 45.6% | 3.1% | 34 s |
| Without, 1 | 11.6% | 23.8% | – | 52.1% | 26.8% | 35 s |
| With, 2 | 11.6% | 23.9% | 1.4% | 89.4% | 10.4% | 46 s |
| Without, 2 | 8.4% | 19.7% | – | 65.5% | 18.1% | 40 s |
| **Mean with / without** | **9.4 / 10.0%** | **21.8 / 21.8%** | | | | |

The rounds differ from each other by more than a small effect would, so a few percent could be hidden. A large effect would have shown.

| Other readings | Value |
| --- | --- |
| Minute from 17:12, just after an install | `siriactionsd` 97%, WindowServer 23%, kernel 21%, all of Chrome about 58%, DynamicMac 3.6% |
| What DynamicMac does (30 s sample, about 1% busy) | SwiftUI updates 57%, timers 18%, Core Animation 11%, clipboard 5%, system monitor 3%, music 3%, sound check 2% |
| Memory | 76 MB two minutes after the start. Build 20: 285 MB after 54 minutes, peak 409 MB |
| Build 20 with sound from Chrome | About 2.5% |
| Build 20 in heavy use | 14% over one minute, peaks up to 57% |
| Heat state reported by macOS | Normal each time. The hot moment itself was not caught |

**Still to measure, before any fix:** a video playing in Chrome, the island pinned open, the System Monitor page, 10 minutes at rest, 30 minutes of use, sync of mail and calendar, a large clipboard history. Each with and without the app where that makes sense.

## Issues

### P1. The moving bars make macOS draw without pause

- **Root cause (guess: nothing was playing during the comparison):** `PlayingBars` runs an endless animation at the rate of the display, up to 120 pictures a second. It sits in a large window with a shadow, a mask and glass, so WindowServer mixes that area again for each picture. The app's own number stays low, because the work is done in another process.
- **Files:** `DesignSystem/PlayingBars.swift`, `IslandKit`.
- **Now:** moves for as long as something plays. **Expected:** looks alive at a small part of the cost.
- **Fix:** 12 to 15 pictures a second, a still picture in low-power mode and with Reduce Motion, no shadow or glass below the bars.
- **Performance:** up to eight times fewer pictures. **Test:** WindowServer and graphics load with music, before and after.

### P2. Two loops ask Chrome at once

- **Root cause:** `MusicWidget.watch()` in the pinned island asks every 2 s, and each open Music or YouTube settings page starts its own loop. `videoTask` checks every 300 ms while Chrome is the source.
- **Files:** `MusicDroplet.swift`, `ConnectionOptions.swift`, `SoundOutput.swift`.
- **Now:** a script over all tabs, several times in 2 s. **Expected:** one loop for all viewers.
- **Fix:** the service counts its viewers and runs one loop. The 300 ms check stops when the extension is connected.
- **Performance:** at most half the scripts, which also cost Chrome time. **Test:** unit test: two viewers, one loop.

### P3. Mail is asked every 3 seconds

- **Root cause:** a visible card counts as "the user is looking". A pinned island is always visible.
- **Files:** `MailDroplet.swift`.
- **Now:** a script to Mail every 3 s. **Expected:** 30 s, and at once when it matters.
- **Fix:** ask when Mail is brought to the front, left, or the island opens. Otherwise every 30 s.
- **Performance:** a tenth of the scripts. **Test:** unit test with a counted source.

### P4. System readings go on when nobody looks

- **Root cause:** `SystemDroplet.sample()` runs every 3 s also with the island closed.
- **Files:** `SystemDroplet.swift`, `SystemDashboard.swift`.
- **Now:** always, which also fills the line of the last minutes. **Expected:** only while a page or card shows them, or a warning is turned on. The line then starts when it is opened.
- **Fix:** the same viewer count as P2. Slower rates for disk and battery.
- **Performance:** fewer wakeups at rest. **Test:** unit test: no viewer, no reading.

### P5. The clipboard is checked up to three times a second

- **Root cause:** macOS has no notice for a new clipboard. The app compares a counter every 300 or 700 ms and asks for the app in front each time.
- **Files:** `ClipboardKit`.
- **Now and expected:** the counter must stay. The app in front can come from macOS's notice.
- **Fix:** keep the app in front from `NSWorkspace` notices, and check every 1 s after two quiet minutes.
- **Performance:** small. **Test:** the existing clipboard tests, and wakeups before and after.

### P6. Expensive effects while the island stays open

- **Root cause:** a cover blurred by 36 points, see-through panes and moving colors are drawn again whenever something below them changes. The time line redraws every second.
- **Files:** `DesignSystem`, `MusicDroplet.swift`.
- **Now:** live effects. **Expected:** the same look from a picture made once.
- **Fix:** blur the cover once when it changes. No live blur below something that moves. Plain panes in low-power mode.
- **Performance:** less graphics load with a pinned island. **Test:** graphics load with the island pinned, before and after.

### P7. The work on the app itself heated the Mac today

- **Root cause:** builds and tests ran on this Mac in about ten blocks between 04:55 and 17:11, each round 1 to 2 minutes, one build 5.5 minutes, with all cores in use.
- **Now:** nothing of it is left running. That was checked.
- **Expected and fix:** one round per milestone.
- **Files:** none. **Performance:** none for users. **Test:** list of processes after each round.

### P8. Memory grows after text is read in pictures

- **Root cause (lead, not proven):** build 20 stood at 285 MB after 54 minutes, with a peak of 409 MB. Its memory held many objects of Apple's text recognition, which reads the text of copied pictures. A fresh start is at 76 MB.
- **Files:** `CaptureKit/TextRecognizer.swift`, `RecognitionQueue.swift`.
- **Now:** the models stay loaded in the app. **Expected:** back near the start value.
- **Fix:** first a test that reads 50 made-up pictures and measures. Then release the objects after each picture. If macOS keeps the models anyway, do the reading in a small helper that ends when it is done. That would be asked for first.
- **Performance:** up to 200 MB less, if the lead is right. **Test:** the same 50 pictures.

### P9. macOS works hard after each install

- **Root cause (strong link, not proven):** after installs at 15:52, 16:06, 16:13 and 17:10 the Shortcuts service of macOS (`siriactionsd`) indexed thousands of entries. It used 97% of a core in the minute from 17:12.
- **Files:** none. DynamicMac has no Shortcuts actions of its own.
- **Now:** new versions were started 26 times today. **Expected:** once per milestone.
- **Fix:** install once per milestone. **Performance:** the largest single load seen today. **Test:** this process after the next install.

### P10. Small updates of the interface at rest

- **Root cause:** more than half of the app's own work without sound is SwiftUI updating views. Which view asks for it is not known yet.
- **Files:** to be found with Instruments in the heat milestone.
- **Now:** 1.3 to 1.4% while the Mac is in use. **Expected:** below 1%.
- **Fix:** find the view, and make it read only what it shows. **Performance:** small. **Test:** the same 30 s sample.

## Looked at and fine

- Repeated opening of the island and windows does not add memory.
- Timers stop while the display sleeps. Closed windows free their content.
- No leftovers of builds, tests or helpers.

## Results after the changes

The same Mac, 23 December 2026, 60 s each, nobody using it, no video. It is still not claimed that the Mac stays cool in general: a playing video, the pinned island and long use are not compared with and without the app yet.

| Case | DynamicMac | WindowServer | Graphics |
| --- | --- | --- | --- |
| Window open, build 23 | 14.2% | 18.3% | 26.9% |
| Window open, build 24, without the moving ring | 0.6% | 3.3% | 5.5% |
| Window closed, build 23, with the app (two rounds) | 0.4%, 0.4% | 13.7%, 13.7% | 0.7%, 0.2% |
| Window closed, without the app | – | 13.3% | 0.2% |

- **Cause of the 14%:** each system reading moved the ring for 0.6 s, and macOS drew the whole window again for each step.
- **Memory:** 71 MB with the window open and 24 MB closed, soon after a start. Build 23 stood at 168 MB after 22 minutes of use. Whether that levels off is not known.
- **Text in pictures (P8):** 50 pictures in a row end at 26 MB, with a peak of 377 MB.
- **After an install (P9):** `siriactionsd` again used one core for about three minutes, then went quiet.

The night of 23 December, 60 s each, with the Mac in use, so the other programs vary a lot:

| Case | DynamicMac | WindowServer | Graphics | Memory |
| --- | --- | --- | --- | --- |
| Build 24, window open, video in Safari | 12.1% | 25.3% | 26.6% | 133 MB after 4 h 28 min, peak 226 MB |
| Build 25, window open, video for part of the time | 10.2% | 35.4% | 20.5% | 96 MB |
| Build 25, window closed, no video (two rounds) | 2.0%, 5.7% | 18.6%, 17.5% | 5.5%, 10.1% | 28 MB, 104 MB |
| Without the app, no video | – | 18.4% | 8.4% | – |

- **Video with the window open:** about half of the app's work was SwiftUI drawing the card again. Every look at the player changed the position, and with it the whole card. Since build 26 a player that only goes on changes nothing but its time row, and a long title scrolls three times instead of for ever. Not measured yet.
- **Not measured:** a video with the window closed, with and without the app.

Build 26 on 24 December, 16 h 13 min after its start (part of that with the Mac locked): 27 s of processor time in all, 95 to 100 MB, peak 167 MB, no crash. With the window closed and a Chrome video playing for 10 of 12 checks it used 2.4% of a core over 60 s. The window open during a video is not measured for this build.
