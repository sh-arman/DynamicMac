# Processor and graphics

Numbers are from the baseline in [PERFORMANCE_AUDIT.md](PERFORMANCE_AUDIT.md).

## G1. The island animation

- **Measured:** 40 movements in 41 s use 13 s of processor time, about 0.3 s each. WindowServer uses 45% of a core meanwhile. Stalls up to 368 ms. 86% of the app's samples are Core Animation commits, with drawing in software (`RIPLayerBltShade`) and `IslandShape.path`.
- **Root causes:**
  1. The current width travels through the environment, so everything in the island is checked again for each picture (`BodyWidth`, `FittedIsland` in `IslandKit/IslandView.swift`).
  2. The lit edge is a gradient along a shape that changes. SwiftUI paints that in software, at the size of the whole island, for each picture (`LitEdge` in `DesignSystem/Surfaces.swift`).
  3. The shadow is made from everything in the island, and content is blurred while it appears. macOS works both out again for each picture.
  4. Home and the tabs are built twice, because `ViewThatFits` tries two versions.
- **Fix:** scale the content as one finished layer, a plain edge and no blur during the movement, the shadow only at rest, no second Home.
- **Expected:** less than half of the processor time per movement and less WindowServer load. To be measured.
- **Test:** the step "island opens and closes 20 times".

## G2. The see-through window

- **Measured:** WindowServer needs 9.7% on Clipboard and Calculator, and 2.7% on the other pages. The app itself does nothing there. Both have a text field with the keyboard.
- **Root cause (suspected):** the blinking cursor changes a few pixels, and because the whole window is glass, macOS mixes all of it with what is behind (`MainView.swift`, `.background { Pane(shape: .rect) }`). Three quarters of that glass are covered with a nearly solid color anyway.
- **Fix:** glass only behind the sidebar. The page gets a solid background.
- **Expected:** Clipboard and Calculator near the other pages. **Test:** the same two steps.

## G3. A playing video

- **Measured in build 24 and 25:** 12.1% and 10.2% with the window open. Build 26 changed the card so that only its time row moves, and used 2.4% with the window closed. Not measured with the window open since.
- **Causes left (seen in code):** the moving bars (12 pictures a second) and the time row (once a second), both in a glass window.
- **Fix:** G2 also helps here. Then measure before more is changed.

## C1. Questions while nothing plays

- **Seen in code, and in the samples of a resting app:** `MusicDroplet.refresh` runs every 4 s for ever: which of four apps run, whether macOS allows asking them, and whether any process makes sound, one question per process. `watchVideo` looks every 2 s, or every 0.5 s for a minute after a Chrome video.
- **Fix:** Core Audio can tell when an app starts or stops making sound. Wait for that instead of asking, and look only while something plays or a player card is open. A slow look every 30 s stays for silent videos and AirPlay.
- **Expected:** most of the resting wakeups gone. **Test:** "closed, resting", and a unit test with a counted source.

## C2. System Monitor

- **Measured:** 1.2%, a stall of 183 to 247 ms when it opens.
- **Root cause:** the list of busy apps is read on the main thread for all open apps, with icons, every 3 s (`SystemReadings.apps`, `SystemDashboard.watchApps`).
- **Fix:** read it away from the main thread, every 5 s. Processor every 3 s, memory 6 s, disk 12 s, battery 60 s, all by the one service there is.
- **Test:** the step "page System Monitor".

## C3. Mouse drags anywhere

- **Seen in code:** to open the tray when a file comes near, the app gets every drag event of every app (`IslandManager.watchDrags`). For each one it asks for the state of the drag clipboard, also when you only select text.
- **Fix:** look at the clipboard only when the pointer is near the island, which is a cheap comparison.
- **Test:** unit test: far from the island, no question. Its cost while dragging has to be measured by hand.

## C4. Readings nobody sees

- **Seen in code:** `SystemDroplet` reads processor, memory, network and disk every 10 s with everything closed, only to have the start of a graph.
- **Fix:** stop unless a page or card shows them, the value beside the notch is on, or a warning is on. Heat and memory warnings come from macOS by themselves.

## C5. Clipboard

- **Seen in code:** macOS has no notice for a new copy, so the app compares a number every 0.7 s (0.3 s after a copy), without letting macOS combine it with other work, and asks which app is in front each time. 8 to 13% of the small resting load.
- **Fix:** allow macOS to combine the checks, 1 s after two quiet minutes, and take the front app from macOS's own notice.
- **Limit:** this check can't go away without missing copies.

## Looked at and fine

Closed windows free their content. No page works while it is hidden (checked in four samples). The rings and lines don't animate. Covers are made small once. Mail looks at one number every 30 s, the calendar at its own list every 30 s. No duplicate services: one per feature, all made in `AppContainer`. Combine is not used.
