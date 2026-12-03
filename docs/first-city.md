# First city walkthrough

Start a standard New City with **Guide: On** (the default). The map's gold tile marks a suggested placement, not a required placement. You can turn it off at any time.

1. Choose **Power Plant** and click the gold tile. Do the same for **Factory**. The first raid is not timed, so there is no penalty for reading the interface before starting.
2. Choose **Turret** and click each suggested tile. The guide tells you how much more steel or cash you need. A powered factory produces steel while you wait. The default opening funds the first turret after about 20 seconds, then the remaining three at roughly 30-second intervals.
3. When four turrets are built, click **Start Wave 1**. Powered turrets handle the wave automatically. You can watch the active Raider count in the HUD.
4. After the first clear, the HUD states the reward and the 20-second rebuild window. Build the suggested fifth turret with the reward. You do not need to click to start Wave 2; the rebuild clock does that.
5. The depot, roads, barracks and RTS orders are optional for this first build. Existing saves without guide metadata load normally. New default-city saves keep the guide's placements available.

## Test evidence

The walkthrough test begins in a fresh default city and uses normal viewport mouse events on the buttons and map. It doesn't grant cash, steel, towers, extra prep, damage, or scripted wave clears. In the fixed-seed accelerated run the fourth turret was ready at 1:51, Wave 1 cleared and funded the fifth turret at 2:13, and Wave 2 began at 2:33. All five waves cleared at 5:02, with 60 out of 100 city HP. Across the seven established raid seeds the first wave cleared in 2:11–2:13 and all five waves cleared in 5:00–5:04, with 60–100 city HP. Set `CITYFRONT_SEED` to each of 7, 29, 101, 325, 512, 2026 and 9991 for the accelerated runs. These are elapsed game-clock times, not human completion times. In a separate fresh-profile normal-speed headless run, with normal game RNG, the fourth turret was ready at about 1:50, the first raid cleared and funded the fifth turret at about 2:11 (100 HP), and Wave 2 began at 2:31.7 actual wall time.

```sh
profile=$(mktemp -d)
env XDG_DATA_HOME="$profile/data" XDG_CONFIG_HOME="$profile/config" XDG_CACHE_HOME="$profile/cache" \
  godot --headless --path . --script res://tests/test_first_city.gd
```

Set `CITYFRONT_REALTIME=1` to play through Wave 2's start using the engine's normal frame clock, rather than the test's accelerated 0.1-second steps. When a graphical session is available, omit `--headless` to observe it. The automated test confirms the control flow and timings, but cannot judge whether a person spots the gold tile immediately, understands the resource choices, or finds the waits enjoyable. The available cloud X11 display did not start, so actual rendered and human checks remain open.
