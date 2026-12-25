# UI and UX redesign plan

Version 0.2 already uses real Liquid Glass. What still looks unfinished: large empty cards, uneven density between widgets, small secondary text over bright wallpapers, and settings that read as one long list.

## Principles

1. **Glass is for surfaces that float.** Windows, the island and menus. Content sits on quiet fills, so text stays readable.
2. **One accent.** Color marks state and action. Icons in lists stay neutral.
3. **Every card earns its space.** A widget with nothing to show becomes compact and offers one action.
4. **Motion explains.** The island grows from where it was touched. Nothing loops.

## Design tokens

| Token | Now | Target |
| --- | --- | --- |
| Type | System styles chosen in each view | Six roles: title, heading, body, label, caption, number |
| Spacing | 4, 8, 12, 20 | Add 2, 16 and 28 |
| Radius | 8, 12, 26 | Nested: inner radius equals outer radius minus padding, scaled by one setting |
| Material | Clear, frosted, aurora, solid | Same four, plus separate choices for windows and the island |
| Border and shadow | Fixed | Three levels each, from settings |
| Motion | One spring, one ease | Off, subtle, full. Reduce Motion always wins |

Components: button (primary, quiet, icon), card, toggle row, slider row, picker row, status row, section, sidebar item, empty state, loading state. Views use only these.

## Appearance settings

System, Light, Dark and Custom. Custom shows the controls from the brief next to a live preview of an island, a card and a button. Blur strength is replaced by glass type and tint, because macOS has no public blur control. Restore Defaults asks once.

The page warns when a low opacity can make text hard to read. It does not measure contrast, because an app cannot see the wallpaper behind it without the Screen Recording permission.

## Settings structure

| Group | Pages |
| --- | --- |
| App | General, Appearance, Shortcuts |
| Island | Island, Modules |
| Content | Clipboard, Screenshots |
| Integrations | Spotify, YouTube, YouTube Music, Chrome, Safari, Gmail, Outlook, Google Calendar, Outlook Calendar |
| Trust | Privacy and security, About |

Every integration page has the same order: status and connect, what to show, notices, sync, data. A control appears only when it does something for that service.

## Island

- **Closed:** at most one icon and one short text on each side of the notch.
- **Open:** a header with tabs, then modules in three columns. Small, wide and full widths.
- **Edit mode:** the library slides in under the layout. Each entry shows a live preview, a description and its settings. Drop targets light up during a drag. Undo, Restore Default and Done stay visible.

## How it is checked

Screenshots of every page in light, dark and custom, over a bright and a dark wallpaper, with Reduce Transparency and Increase Contrast. VoiceOver order for settings and edit mode. The owner looks at each milestone on the real Mac.
