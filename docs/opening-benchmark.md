# Cityfront opening benchmark

Godot 4.7.2, current default new-city layout, six fixed scripted openings and seven fixed seeds for the existing raid entry RNG. All 42 runs reached a terminal state in at most six simulated minutes after the first raid; none timed out. Gameplay itself is unchanged by this benchmark.

| Opening | Prep time | Opening force | Wins | Final city HP in wins |
|---|---:|---|---:|---:|
| Unpowered turret (negative control) | 30 s | 1 inactive turret | 0/7 | — |
| Quick turrets | 100 s | 3 powered turrets | 0/7 | — |
| Four turrets | 125 s | 4 powered turrets | 7/7 | 60–100 |
| Stockpiled turrets | 177 s | 4 powered turrets | 7/7 | 60–100 |
| Barracks and route only | 135 s | 3 tanks, 0 turrets | 3/7 | 100 |
| Barracks and captured depot | 135 s | 7 tanks, 0 turrets | 6/7 | 100 |

The four-turret openings both attempt to fund a fifth turret during rebuild windows; neither uses the depot. The quick opening never reinforces. So these results demonstrate a shorter reliable **scripted build order**, not a controlled estimate of one turret's marginal effect. Cutting prep from 177 to 125 seconds produced the same per-seed outcome and final HP in this sample. The four-turret 125 s plan took roughly another three simulated minutes after pressing Start Raid.

The two supply openings build the same factory, power plant, barracks and road, then use the same reinforcement policy. One sends the first tank onto the depot; the control sends it to the neighboring tile. The comparison measures the combined effect of claiming the depot, slightly different tank placement and the extra automatic tank production, not income alone. With the depot, automatic production put the recovered steel into tanks before the operator could accumulate enough to open with a turret. In the control, seeds 7, 325 and 512 lost after wave three and seed 29 lost after wave four. With the depot, only seed 325 lost, after wave four. With the depot the sampled corridor remained supplied throughout all seven fights; road cuts and backup routing are validated separately in the supply regression suite. This benchmark does not show how often a more exposed corridor would be cut.

## Reproduce

From the repository root with Godot 4.7.2:

```sh
set -o pipefail
timeout 60s godot --headless --path . --script res://tests/benchmark_openings.gd \
  | sed -n '/^plan,/,$p' > /tmp/cityfront-openings.csv
diff -u docs/opening-benchmark.csv /tmp/cityfront-openings.csv
```

The test drives the normal scene at 0.1-second steps using its production, construction, move-order and raid paths. Seeds and per-trial HP, elapsed times and terminal waves are in `opening-benchmark.csv`. Replay results are observed under this Godot version, not a guarantee across future engine versions or arbitrary cities. Rows record city HP including nominal 100 when reached and zero on loss.

## Next human playtest

Compare the four-turret opening and the depot opening without telling the player where to place everything. Time from first action to first raid; note whether the player discovers the power/steel dependencies, reads the depot marker and road state, and has interesting decisions during preparation. Try playing without waiting in place while resources accumulate. Also check how surprising automatic tank production is when saving steel for defenses. An optional barracks production toggle would let players act on that choice, but no balance constants or mechanics were changed on the basis of this small sample.
