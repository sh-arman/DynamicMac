# Battery and heat

**What the numbers say:** the resting app uses about 1 mW. That can't heat a Mac. A movement of the island uses about 180 mW in the app, and more in WindowServer, for as long as it lasts. If the Mac is hot while the app rests, something else causes it: in the audit of 23 December Chrome used 45 to 90% of a core, and macOS's Shortcuts service 97% for minutes after each install.

| Load | Energy of the app | State |
| --- | --- | --- |
| Installed app, resting for an hour | 0.9 mW | measured |
| Island open | 1.1 to 1.5 mW | measured |
| System Monitor | 4.2 to 4.9 mW | measured |
| Changing pages all the time | 80 mW | measured |
| Opening and closing the island all the time | 172 to 185 mW | measured |
| A video with the window open | – | not measured on build 28 |
| Real time on battery | – | not measured |

The energy is the number macOS keeps for this one process. It leaves out what the app causes in WindowServer and in the display. That is why WindowServer is listed next to it.

## Findings

- **B1. 4.4 wakeups a second at rest** (measured), 0.7 with test data and no other apps to ask. **Cause:** C1, C4 and C5 in [CPU_GPU_ANALYSIS.md](CPU_GPU_ANALYSIS.md). **Fix:** those, and letting macOS combine checks. **Test:** wakeups over 10 minutes.
- **B2. On battery nothing changes by itself** (seen in code). Low-power mode exists, by switch or following macOS, but a Mac on battery without it works like one on mains. **Fix:** on battery the slower pace, with the same look.
- **B3. An island that was left open goes on working** (likely in the measured hour: its samples show the widgets). **Fix:** after two minutes without any input, open cards pause until someone is back.
- **B4. Network:** each connected account every 2 minutes or as chosen. **Fix:** every 5 minutes on battery, 10 in low-power mode, calendar every 15. **Test:** unit test of the pace.
- **B5. Disk:** nothing written in an hour. Fine.

It will not be said that the battery lasts longer because the processor does less. That needs a test on battery.
