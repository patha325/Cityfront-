# Cityfront

A shared-city game prototype: build the city, develop its economy, then defend it in an RTS battle. The same city state is saved and loaded across play sessions and will later feed the 3D and flight views.

## Run

Open the repository root (`project.godot`) in Godot 4.7.2 or later and press **F6/F5** (or Run Project). The project uses GDScript and Godot's Compatibility renderer.

The browser mockup remains at [`prototype/index.html`](prototype/index.html). It is useful for quick layout previews; the Godot project is now the gameplay implementation.

## Current vertical slice

- 32×20 top-down city grid, with support for loading earlier 24×18 browser layouts
- Build roads, homes, factories, power plants, barracks, and turrets around a headquarters
- Cash, population, steel production, power supply and demand, and automatic tank production
- RTS mode with tank selection, visible move routes, and automatic replanning around buildings
- Five sequential raid waves, powered defenses, victory/defeat, and a fresh-city restart; raids route around obstacles and can breach walls
- Save/load JSON that preserves city layout, economy, units, and wave progress
- Imports the earlier version 1 browser JSON layout; new saves use schema version 2

## Controls

- Click a build tool, then click a map tile to place it
- Right-click a tile in City Builder mode to demolish it
- **Tab** switches between City Builder and RTS modes
- In RTS mode, left-click a friendly tank and right-click an open tile to give it a move order
- **Space** deploys a tank from a barracks if resources allow
- **Start Raid** begins the first wave when you are ready. Each clear before the finale awards $80 and 25 steel and opens a 20-second rebuild window. Press **Start Raid** during that window to advance early.
- **New City** asks before resetting the layout and campaign
- **R**, **1–5**, and **X** select road, homes, factory, power, barracks, turret, and bulldoze tools

## Shared city file

Schema version 2 contains `cityId`, `name`, `width`, `height`, `roads`, `buildings`, `units`, `resources`, and `wave`. New saves optionally include a `siege` object tracking how many waves are cleared, rebuild time, and the economy tick count. Old v2 saves and v1 browser layouts still load. Coordinates and object state are serialized independently of rendering, so a future 3D renderer can read the same city model.

## Checks

Run the headless navigation regression suite from the repository root:

```sh
godot --headless --path . --script res://tests/test_navigation.gd
godot --headless --path . --script res://tests/test_siege.gd
```

Routing uses four-directional grid movement. Buildings block movement; roads and empty tiles are traversable. Units do not block each other. Routes are recalculated as buildings are placed or demolished. The shared save format is unchanged.

## Next milestones

Tune early-game pacing against collected playtimes, then add a capturable industrial site with a defended supply route to make placement and movement matter. Add 3D rendering only once the shared map format and 2D loop are stable. The browser isometric view is still a visual mockup, not a full 3D renderer. Flight mode remains a later expansion.
