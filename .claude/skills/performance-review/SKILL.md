---
name: performance-review
description: Performance targets and how to measure them in DynamicMac. Use for polling, animation, image, search or memory work, and before closing a milestone.
---
# Performance review

Measure a release build on a real Mac against the targets in `IMPLEMENTATION_PLAN.md`. CI timings do not count.

- **Idle:** Activity Monitor or `top` over 10 minutes, with the app closed to the menu bar.
- **Animation:** the Animation Hitches and SwiftUI instruments while expanding and collapsing.
- **Memory:** Allocations and Leaks across repeated open and close cycles.
- **Search:** a seeded database of 10,000 clips.

## Common causes

- A timer that keeps running while locked, asleep, paused or hidden.
- Decoding a full image to show a thumbnail. Downsample with ImageIO.
- Work on the main actor that belongs off it.
- A large observable model that redraws every view on each change.
- Loading a whole history instead of a page.

Report the number, the target, the Mac and the build. Fix only what the measurement shows.
