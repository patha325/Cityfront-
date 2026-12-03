# Cityfront

A shared-city game prototype: build the city, develop its economy, then defend it in an RTS battle. The same city state is saved and loaded across play sessions and will later feed the 3D and flight views.

## Run

Open the repository root (`project.godot`) in Godot 4.7.2 or later and press **F6/F5** (or Run Project). The project uses GDScript and Godot's Compatibility renderer.

The browser mockup remains at [`prototype/index.html`](prototype/index.html). It is useful for quick layout previews; the Godot project is now the gameplay implementation.

## Current vertical slice

- 32×20 top-down city grid, with support for loading earlier 24×18 browser layouts
- Build roads, homes, factories, power plants, barracks, and turrets around a headquarters
- Cash, population, steel production, power supply and demand, and automatic tank production
- Optional industrial depot objective: occupy the marked D tile with a tank and keep a road corridor to headquarters open
- RTS mode with tank selection, visible move routes, and automatic replanning around buildings
- Five sequential raid waves, powered defenses, victory/defeat, and a fresh-city restart; raids route around obstacles and can breach walls
- Save/load JSON that preserves city layout, economy, units, and wave progress
- Imports the earlier version 1 browser JSON layout; new saves use schema version 2

## First ten minutes

The optional **Guide: On** starts with a suggested power plant, factory, and turret placements. Follow the gold tile, build each turret when you can afford it, and start Wave 1 when ready. During the first rebuild window the guide suggests a fifth turret. See the [walkthrough and test results](docs/first-city.md).

## Controls

- Click a build tool, then click a map tile to place it
- Right-click a tile in City Builder mode to demolish it
- **Tab** switches between City Builder and RTS modes
- In RTS mode, left-click a friendly tank and right-click an open tile to give it a move order
- **Space** requests an extra tank. A powered barracks also produces tanks automatically when there is a clear exit and $90, 55 steel, and 3 population are available per tank.
- **Start Wave 1** begins the first wave when you are ready. There is no opening timer or mandatory build order. The HUD recommends a power plant, a factory, and four powered turrets as a starting defense. Each clear before the finale awards $80 and 25 steel and opens a 20-second rebuild window. Press **Start Wave** during that window to advance early.
- **New City** asks before resetting the layout and campaign
- **R**, **1–5**, and **X** select road, homes, factory, power, barracks, turret, and bulldoze tools

## Industrial depot

On a new city, switch to RTS mode and move a tank onto the **D** tile. Two uninterrupted seconds of uncontested occupation capture it; a friendly tank may leave afterward. Lay a continuous cardinal road from a neighbor of headquarters to a neighbor of the depot. When controlled and connected, the site supplies **$5 and 3 steel per simulation second** on top of normal production. Buildings on the corridor or raiders occupying it cut that route; a second route can carry supplies instead. Raiders on the depot itself block income and can take it if left unopposed. The standard five-wave victory is still possible without using the depot. The HUD explains capture progress, missing connection, active supply, and interruptions.

## Shared city file

Schema version 2 contains `cityId`, `name`, `width`, `height`, `roads`, `buildings`, `units`, `resources`, and `wave`. New saves optionally include a `siege` object tracking how many waves are cleared, rebuild time, and the economy tick count. A new city also saves an optional `depot` coordinate and ownership flag; routes are recalculated and partial capture starts over. Old v2 saves and v1 browser layouts still load without adding a site. Coordinates and object state are serialized independently of rendering, so a future 3D renderer can read the same city model.

## Checks

Run the headless navigation regression suite from the repository root:

```sh
godot --headless --path . --script res://tests/test_navigation.gd
godot --headless --path . --script res://tests/test_siege.gd
godot --headless --path . --script res://tests/test_supply.gd
godot --headless --path . --script res://tests/test_hud.gd
godot --headless --path . --script res://tests/test_first_city.gd
```

For a native visual smoke on a machine with a graphical session, omit `--headless` from the HUD command. Set `CITYFRONT_SCREENSHOTS` to an existing directory to save three rendered onboarding states. The headless test still sends viewport mouse events through the real controls and checks layout bounds.

Routing uses four-directional grid movement. Buildings block movement; roads and empty tiles are traversable. Units do not block each other. Routes are recalculated as buildings are placed or demolished. The shared save format is unchanged.

## Next milestones

See the [repeatable opening benchmark](docs/opening-benchmark.md) for the scripted timings, win rates, and remaining playtest questions.


Tune early-game pacing and depot payoff across alternative build orders and several raid seeds. Add 3D rendering only once the shared map format and 2D loop are stable. The browser isometric view is still a visual mockup, not a full 3D renderer. Flight mode remains a later expansion.
