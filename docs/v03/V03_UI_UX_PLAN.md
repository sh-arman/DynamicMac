# DynamicMac 0.3: design and interaction

## The idea

One black body that belongs to the notch. It is never replaced by another window or view. It only changes size, corners and content.

## Shape

- **Closed on a notch:** exactly the notch, invisible. Idle can also show a thin glow or a small symbol, if you turn that on.
- **Concave top corners.** Where the body meets the top edge, two small curves flow outward into the menu bar, as in your first and third picture. They grow from 0 to about 12 points as it opens.
- **Bottom corners** grow from the notch's own radius to about 32 points when open.
- **Black at the top, always.** Your glass, tint and opacity apply below the notch, and black stays the default for the island.
- **Without a notch:** the same body as a pill, with round corners on all sides.

## Three sizes

| Size | Shows | Example |
| --- | --- | --- |
| Minimal | Notch only, or one symbol | Nothing is happening |
| Compact | Something left and right of the notch | Cover left, bars right. With two activities, one on each side |
| Expanded | Tabs, activity, modules | Player with progress and large controls |

Swiping up on the open island folds it. A two-finger swipe left or right changes the activity. A click does the same for people who do not use gestures.

## Motion

- One spring moves width, height and corners together. The start value is 0.38 seconds with a small bounce, and speed is a setting.
- Content appears after the body has room: it fades in over 0.15 seconds, slightly blurred and scaled from 96%. On closing it leaves first, then the body shrinks to the center.
- The cover moves from the compact spot to its place in the player instead of appearing twice.
- Any animation can be reversed halfway and continues from where it is.
- Reduce Motion replaces all of this with a short fade.

## Behavior

| Input | Result |
| --- | --- |
| Pointer rests on the notch | A small swell at once, opens after the delay (60 to 600 ms, default 140) |
| Pointer leaves | Closes after the delay (0 to 3 seconds, default 0.4) |
| Click | Opens and stays |
| Pin button | Stays, also after a click elsewhere |
| Escape or click elsewhere | Closes. Opens again only after the pointer has left |
| File comes near | Opens the tray with a clear drop area |
| Something is typed, dragged or a menu is open | Never closes |

## Priorities

1. A file being dragged. 2. What you opened. 3. Meeting about to start, timer finished. 4. Mail, download, screenshot. 5. Music. 6. Copy confirmation.

A higher one may take the front. A lower one waits in line or takes the second compact spot. Nothing is thrown away before it was shown or has expired. Quiet hours let only level 3 through.

## Open island

Tabs on the left of the notch, quick controls on the right: pin, edit, settings, close. Below, cards in three columns with three heights, so a card with little content is no longer as tall as one with much.

Improvements over today: larger titles, one accent color for each source, real empty states with one action, no row of equal grey boxes.

## Layout editor

The real island is the preview. It opens and changes while you move a control.

- **Size and place:** width, expanded height, corners, offset from the top. Left, center or right for the pill. The notch island stays at the notch, because a notch cannot move.
- **Behavior:** hover delay, collapse delay, speed, click or hover, display.
- **Look:** idle style, spacing, what shows in compact.
- **Modules:** library with a live preview of every module, an insertion line while dragging, small, wide or tall size, and settings for each.
- **Presets:** Minimal, Compact, Balanced (default), Expanded, Music Focus, Productivity, and your own saved ones. Restore asks first.

## Appearance

The existing appearance store stays. New are the island's own controls, a material preview for each surface and shared styles for cards, rows, buttons and empty states. Glass is for the frame and controls. Text sits on a calm surface with checked contrast. macOS offers no public control for the amount of blur, so the choice stays clear or frosted.

## Settings

The sidebar order follows your list. A page appears together with its working feature, so no page is empty. Titles get their own bar, so text no longer runs under them.

## Main window

Calendar, Notes, Calculator, System Monitor, and Clean and Optimize are too large for the island. They live in one main window with a sidebar. The island shows their short form. A command palette finds every page and action from the keyboard.

## About

New arrangement with the existing original icon, version and build, Shajedul Hasan Arman, "Computer Science PhD researcher and software developer.", both email addresses, LinkedIn, website, GitHub, licenses, policy and the open-source line.

## How we judge it

You get a slow-motion recording from the real notch after milestones 1 and 2, before anything is built on top. Pictures cannot prove an animation.
