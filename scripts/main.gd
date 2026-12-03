extends Node2D

const CELL := 32
const MAP_ORIGIN := Vector2(20, 176)
const SAVED_UNIT_ORIGIN := Vector2(20, 132)
const DEFAULT_WIDTH := 32
const DEFAULT_HEIGHT := 20
const CARDINALS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const NO_CELL := Vector2i(-1, -1)
const MAX_WAVES := 5
const REBUILD_SECONDS := 20.0
const GUIDE_POWER := Vector2i(4, 6)
const GUIDE_FACTORY := Vector2i(5, 6)
const GUIDE_TURRETS := [
	Vector2i(9, 8), Vector2i(8, 10), Vector2i(10, 10), Vector2i(10, 6), Vector2i(6, 9),
	Vector2i(9, 7), Vector2i(8, 9), Vector2i(11, 8), Vector2i(7, 6),
]
const DEPOT_CAPTURE_SECONDS := 2.0
const DEPOT_STEEL_PER_TICK := 3.0
const DEPOT_CASH_PER_TICK := 5.0
const INITIAL_RESOURCES := {"cash": 900.0, "steel": 120.0, "population": 35, "city_hp": 100.0}
const BRIEFING := "Choose a build tool, then click a map tile. Hover over tools for costs and details."
const TOOL_HELP := {
	"road": "Connect headquarters to the industrial depot.",
	"residential": "Adds room for 12 more residents.",
	"industrial": "Produces 2 steel/s when powered and staffed.",
	"power": "Supplies 12 power for factories and defenses.",
	"barracks": "Automatically builds tanks while powered and affordable. Space requests an extra tank. Each costs $90, 55 steel and 3 population.",
	"turret": "Automatically defends nearby tiles while powered.",
	"bulldoze": "Clears a road or building, except headquarters."
}
const BUILDING_COLORS := {
	"hq": Color("d9bd78"), "residential": Color("73af80"),
	"industrial": Color("bd805e"), "civic": Color("d9bd78"), "power": Color("7191bd"),
	"barracks": Color("8195c7"), "turret": Color("c77e78")
}
const COSTS := {
	"road": {"cash": 10, "steel": 0}, "residential": {"cash": 80, "steel": 0},
	"industrial": {"cash": 150, "steel": 40}, "power": {"cash": 180, "steel": 60},
	"barracks": {"cash": 220, "steel": 90}, "turret": {"cash": 160, "steel": 60}
}
const BUILDING_NAMES := {
	"hq": "Headquarters", "residential": "Homes", "industrial": "Factory", "civic": "Civic",
	"power": "Power Plant", "barracks": "Barracks", "turret": "Turret"
}

var map_width := DEFAULT_WIDTH
var map_height := DEFAULT_HEIGHT
var roads: Dictionary = {}
var buildings: Dictionary = {}
var units: Array[Dictionary] = []
var mode := "build"
var selected_tool := "residential"
var selected_unit_id := -1
var resources := INITIAL_RESOURCES.duplicate()
var city_id := "cityfront-demo"
var city_name := "New City"
var tick_accumulator := 0.0
var barracks_accumulator := 0.0
var wave_accumulator := 0.0
var wave := 0
var game_over := false
var waves_cleared := 0
var economy_ticks := 0
var depot_cell := NO_CELL
var depot_owned := false
var depot_progress := 0.0
var depot_route_live := false
var depot_road_present := false
var depot_enemy_present := false
var depot_friendly_present := false
var message := BRIEFING
var rng := RandomNumberGenerator.new()
var file_dialog: FileDialog
var status_label: Label
var phase_label: Label
var depot_label: Label
var resource_label: Label
var mode_button: Button
var raid_button: Button
var guide_button: Button
var guide_enabled := true
var guide_default_city := false
var guide_tile := NO_CELL
var guide_tool := ""
var new_city_dialog: ConfirmationDialog
var buttons: Dictionary = {}
var unit_id_counter := 1
var navigation := AStarGrid2D.new()
var navigation_dirty := true
var navigation_revision := 0


func _ready() -> void:
	rng.randomize()
	_build_ui()
	_reset_city()


func _reset_city() -> void:
	_clear_session()
	map_width = DEFAULT_WIDTH
	map_height = DEFAULT_HEIGHT
	city_id = "cityfront-%d" % int(Time.get_unix_time_from_system())
	city_name = "New City"
	_add_building(Vector2i(7, 8), "hq", false)
	_add_building(Vector2i(8, 8), "residential", false)
	roads[_key(Vector2i(9, 8))] = true
	depot_cell = Vector2i(13, 8)
	guide_default_city = true
	message = BRIEFING
	_refresh_hud()
	queue_redraw()


func _clear_session() -> void:
	roads.clear()
	buildings.clear()
	units.clear()
	resources = INITIAL_RESOURCES.duplicate()
	mode = "build"
	selected_tool = "residential"
	selected_unit_id = -1
	unit_id_counter = 1
	navigation_dirty = true
	tick_accumulator = 0.0
	barracks_accumulator = 0.0
	wave_accumulator = 0.0
	wave = 0
	waves_cleared = 0
	economy_ticks = 0
	guide_default_city = false
	guide_tile = NO_CELL
	guide_tool = ""
	depot_cell = NO_CELL
	depot_owned = false
	depot_progress = 0.0
	depot_route_live = false
	depot_road_present = false
	depot_enemy_present = false
	depot_friendly_present = false
	game_over = false
	if is_instance_valid(mode_button):
		mode_button.text = "RTS Mode"
	for kind in buttons:
		buttons[kind].button_pressed = kind == selected_tool


func _process(delta: float) -> void:
	if game_over:
		return
	tick_accumulator += delta
	barracks_accumulator = minf(8.0, barracks_accumulator + delta)
	while tick_accumulator >= 1.0:
		tick_accumulator -= 1.0
		_economy_tick()
	if barracks_accumulator >= 8.0:
		_production_tick()
	if wave > 0 and wave == waves_cleared and wave < MAX_WAVES:
		wave_accumulator += delta
		if wave_accumulator >= REBUILD_SECONDS:
			_start_wave()
	_update_units(delta)
	if not game_over:
		_update_turrets(delta)
		_update_depot_capture(delta)
		if wave > waves_cleared and _count_team("enemy") == 0:
			_clear_wave()
	_refresh_hud()
	queue_redraw()


func _clear_wave() -> void:
	waves_cleared = wave
	wave_accumulator = 0.0
	if waves_cleared == MAX_WAVES:
		message = "City defended. Five waves repelled."
		game_over = true
	else:
		resources["cash"] = float(resources["cash"]) + 80.0
		resources["steel"] = float(resources["steel"]) + 25.0
		message = "Wave %d cleared. +$80 and +25 steel to rebuild." % wave


func _draw() -> void:
	var map_rect := Rect2(MAP_ORIGIN, Vector2(map_width * CELL, map_height * CELL))
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color("111a1d"), true)
	for y in range(map_height):
		for x in range(map_width):
			var tile := Vector2i(x, y)
			var rect := Rect2(MAP_ORIGIN + Vector2(x * CELL, y * CELL), Vector2(CELL, CELL))
			var base_color := Color("283a3b") if (x + y) % 2 == 0 else Color("253638")
			draw_rect(rect, base_color, true)
			draw_rect(rect, Color("405454"), false, 1.0)
			var key := _key(tile)
			if roads.has(key):
				draw_rect(rect.grow(-4), Color("737f82"), true)
				draw_line(rect.position + Vector2(7, CELL / 2), rect.position + Vector2(CELL - 7, CELL / 2), Color("d6d0a5"), 2.0)
			if buildings.has(key):
				_draw_building(rect, buildings[key])
			if tile == depot_cell:
				_draw_depot(rect)
	if guide_tile != NO_CELL and mode == "build":
		var center := _cell_center(guide_tile)
		var border := Rect2(center - Vector2(13, 13), Vector2(26, 26))
		var gold := Color("f5d477")
		draw_rect(border, Color(0.95, 0.79, 0.38, 0.16))
		draw_rect(border, gold, false, 2.0)
		draw_string(ThemeDB.fallback_font, center + Vector2(-4, 5), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, gold)
	for unit in units:
		_draw_unit(unit)
	if selected_unit_id >= 0:
		var chosen := _find_unit(selected_unit_id)
		if not chosen.is_empty():
			draw_arc(chosen["position"], 15.0, 0.0, TAU, 32, Color("f4df9d"), 2.0)
			if mode == "battle":
				var from: Vector2 = chosen["position"]
				var route: Array = chosen.get("route", [])
				for i in range(int(chosen.get("route_index", 0)), route.size()):
					var to := _cell_center(route[i])
					draw_line(from, to, Color("e1c66c"), 2.0, true)
					from = to
				if not route.is_empty():
					draw_circle(from, 3.0, Color("f4df9d"))
	draw_rect(map_rect, Color("99b5a9"), false, 2.0)

	if mode == "battle":
		draw_string(ThemeDB.fallback_font, Vector2(24, 168), "RTS COMMAND: select a tank, then right-click to move", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("f1d991"))
	else:
		draw_string(ThemeDB.fallback_font, Vector2(24, 168), "CITY BUILDER: choose a tool above and click a tile", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("b7d9c7"))


func _draw_depot(rect: Rect2) -> void:
	var color := Color("7ed4b0") if depot_route_live else (Color("eac16e") if depot_owned else Color("b8a8ca"))
	var center := rect.get_center()
	draw_rect(rect.grow(-3), color, false, 2.0)
	draw_circle(center, 9.0, color)
	draw_string(ThemeDB.fallback_font, center + Vector2(-4, 4), "D", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("172025"))


func _draw_building(rect: Rect2, building: Dictionary) -> void:
	var kind: String = building.get("kind", "residential")
	var color: Color = BUILDING_COLORS.get(kind, Color.WHITE)
	var inset := rect.grow(-5)
	draw_rect(inset, color, true)
	draw_rect(inset, Color("162326"), false, 2.0)
	var letter := kind.substr(0, 1).to_upper()
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(11, 21), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("182427"))
	if building.get("hp", 100.0) < 100.0:
		var ratio: float = clampf(float(building["hp"]) / 100.0, 0.0, 1.0)
		draw_rect(Rect2(rect.position + Vector2(3, CELL - 5), Vector2((CELL - 6) * ratio, 3)), Color("e17a6e"), true)


func _draw_unit(unit: Dictionary) -> void:
	var position: Vector2 = unit["position"]
	var color := Color("73d09a") if unit["team"] == "blue" else Color("e47768")
	draw_circle(position, 10.0, color)
	draw_arc(position, 10.0, 0.0, TAU, 24, Color("111a1d"), 2.0)
	draw_line(position, position + Vector2(11, 0), Color("182327"), 4.0)
	var hp_ratio: float = clampf(float(unit["hp"]) / float(unit["max_hp"]), 0.0, 1.0)
	draw_rect(Rect2(position + Vector2(-11, -16), Vector2(22, 3)), Color("5b2828"), true)
	draw_rect(Rect2(position + Vector2(-11, -16), Vector2(22 * hp_ratio, 3)), Color("8ed39e"), true)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	panel.custom_minimum_size = Vector2(0, 151)
	layer.add_child(panel)
	var rows := VBoxContainer.new()
	panel.add_child(rows)
	var top := HBoxContainer.new()
	rows.add_child(top)
	mode_button = _button("RTS Mode", func(): _toggle_mode())
	top.add_child(mode_button)
	top.add_child(_button("Save City", func(): _open_file_dialog(true)))
	top.add_child(_button("Load City", func(): _open_file_dialog(false)))
	raid_button = _button("Start Raid", _start_wave)
	top.add_child(raid_button)
	top.add_child(_button("New City", func(): new_city_dialog.popup_centered()))
	guide_button = _button("Guide: On", _toggle_guide)
	top.add_child(guide_button)
	resource_label = Label.new()
	resource_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(resource_label)
	var tools_row := HBoxContainer.new()
	rows.add_child(tools_row)
	for kind in ["road", "residential", "industrial", "power", "barracks", "turret", "bulldoze"]:
		var tool_name: String = BUILDING_NAMES.get(kind, "Road" if kind == "road" else "Bulldoze")
		var button := _button(tool_name, _select_tool.bind(kind))
		button.toggle_mode = true
		var cost: Dictionary = COSTS.get(kind, {})
		button.tooltip_text = str(TOOL_HELP[kind])
		if not cost.is_empty():
			button.tooltip_text = "$%d / %d steel to build. " % [cost["cash"], cost["steel"]] + button.tooltip_text
		button.custom_minimum_size.x = 105
		buttons[kind] = button
		tools_row.add_child(button)
	buttons["residential"].button_pressed = true
	phase_label = Label.new()
	phase_label.add_theme_color_override("font_color", Color("f1d991"))
	phase_label.clip_text = true
	rows.add_child(phase_label)
	depot_label = Label.new()
	depot_label.add_theme_color_override("font_color", Color("a3dbc8"))
	depot_label.clip_text = true
	rows.add_child(depot_label)
	status_label = Label.new()
	status_label.text = message
	status_label.clip_text = true
	rows.add_child(status_label)
	file_dialog = FileDialog.new()
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.add_filter("*.json", "City layout JSON")
	file_dialog.file_selected.connect(_on_file_selected)
	layer.add_child(file_dialog)
	new_city_dialog = ConfirmationDialog.new()
	new_city_dialog.title = "Start a new city?"
	new_city_dialog.dialog_text = "Unsaved progress in the current city will be lost."
	new_city_dialog.ok_button_text = "Start New City"
	new_city_dialog.confirmed.connect(_reset_city)
	layer.add_child(new_city_dialog)
	_refresh_hud()


func _button(label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.pressed.connect(callback)
	return button


func _toggle_guide() -> void:
	guide_enabled = not guide_enabled
	_refresh_hud()
	queue_redraw()


func _toggle_mode() -> void:
	if game_over:
		return
	mode = "battle" if mode == "build" else "build"
	mode_button.text = "City Builder" if mode == "battle" else "RTS Mode"
	message = "Select a friendly tank and right-click to move it." if mode == "battle" else "Build up the city and prepare for the next raid."
	_refresh_hud()
	queue_redraw()


func _select_tool(kind: String) -> void:
	if game_over:
		return
	selected_tool = kind
	for tool_kind in buttons.keys():
		buttons[tool_kind].button_pressed = tool_kind == kind
	message = "Selected: %s" % (BUILDING_NAMES.get(kind, "Bulldoze"))
	_refresh_hud()


func _unhandled_input(event: InputEvent) -> void:
	if game_over:
		return
	if event is InputEventMouseButton and event.pressed:
		var cell := _mouse_to_cell(event.position)
		if not _inside_map(cell):
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if mode == "build":
				_place(cell, selected_tool)
			else:
				_select_unit(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if mode == "build":
				_bulldoze(cell)
			else:
				_order_selected(cell)
	elif event is InputEventKey and event.pressed and not event.echo:
		var key_map := {KEY_R: "road", KEY_1: "residential", KEY_2: "industrial", KEY_3: "power", KEY_4: "barracks", KEY_5: "turret", KEY_X: "bulldoze"}
		if key_map.has(event.keycode):
			_select_tool(key_map[event.keycode])
		elif event.keycode == KEY_TAB:
			_toggle_mode()
		elif event.keycode == KEY_SPACE:
			_spawn_friendly()


func _place(cell: Vector2i, kind: String) -> void:
	if game_over or not _inside_map(cell):
		return
	if kind == "bulldoze":
		_bulldoze(cell)
		return
	if cell == depot_cell:
		message = "The depot tile is reserved. Connect a road beside it."
		_refresh_hud()
		return
	if kind == "road":
		if roads.has(_key(cell)) or buildings.has(_key(cell)):
			return
		var road_cost: Dictionary = COSTS["road"]
		if float(resources["cash"]) < road_cost["cash"]:
			message = "Not enough cash for a road."
		else:
			resources["cash"] = float(resources["cash"]) - road_cost["cash"]
			roads[_key(cell)] = true
			message = "Road placed."
			_update_supply_status()
		_refresh_hud()
		return
	if buildings.has(_key(cell)):
		message = "That tile already has a building."
		_refresh_hud()
		return
	for unit in units:
		if _mouse_to_cell(unit["position"]) == cell:
			message = "Move the unit before building on that tile."
			_refresh_hud()
			return
	var cost: Dictionary = COSTS.get(kind, {})
	if cost.is_empty():
		return
	if float(resources["cash"]) < cost["cash"] or float(resources["steel"]) < cost["steel"]:
		message = "%s needs %s more. Cost: $%d and %d steel." % [BUILDING_NAMES.get(kind, kind), _missing_cost(kind), cost["cash"], cost["steel"]]
		_refresh_hud()
		return
	resources["cash"] = float(resources["cash"]) - cost["cash"]
	resources["steel"] = float(resources["steel"]) - cost["steel"]
	_add_building(cell, kind, true)


func _add_building(cell: Vector2i, kind: String, show_message: bool) -> void:
	buildings[_key(cell)] = {"x": cell.x, "y": cell.y, "kind": kind, "hp": 100.0, "owner": "player"}
	navigation_dirty = true
	if show_message:
		message = "%s built." % BUILDING_NAMES.get(kind, kind)
		_update_supply_status()
	_refresh_hud()
	queue_redraw()


func _bulldoze(cell: Vector2i) -> void:
	var key := _key(cell)
	if game_over or str(buildings.get(key, {}).get("kind", "")) == "hq":
		return
	var changed := roads.erase(key)
	if buildings.erase(key):
		changed = true
		navigation_dirty = true
	message = "Tile cleared." if changed else "Nothing to demolish here."
	if changed:
		_update_supply_status()
	_refresh_hud()
	queue_redraw()


func _power_supply() -> int:
	return _count_buildings("power") * 12


func _power_demand() -> int:
	return _count_buildings("industrial") * 3 + _count_buildings("barracks") * 2 + _count_buildings("turret")


func _update_depot_capture(delta: float) -> void:
	if depot_cell == NO_CELL:
		return
	var friendly_here := false
	var enemy_here := false
	for unit in units:
		if float(unit["hp"]) > 0.0 and _mouse_to_cell(unit["position"]) == depot_cell:
			friendly_here = friendly_here or unit["team"] == "blue"
			enemy_here = enemy_here or unit["team"] == "enemy"
	depot_enemy_present = enemy_here
	depot_friendly_present = friendly_here
	if (friendly_here and enemy_here) or (not friendly_here and not enemy_here):
		depot_progress = 0.0
		return
	if friendly_here == depot_owned:
		depot_progress = 0.0
		return
	depot_progress += delta
	if depot_progress + 0.00001 >= DEPOT_CAPTURE_SECONDS:
		depot_owned = friendly_here
		depot_progress = 0.0
		_update_supply_status()
		message = "Industrial depot captured." if friendly_here else "Industrial depot lost."


func _depot_has_supply(ignore_hostiles: bool = false) -> bool:
	if (not depot_owned and not ignore_hostiles) or depot_cell == NO_CELL:
		return false
	var blocked: Dictionary = {}
	if not ignore_hostiles:
		for unit in units:
			if unit["team"] == "enemy" and float(unit["hp"]) > 0.0:
				blocked[_key(_mouse_to_cell(unit["position"]))] = true
	if blocked.has(_key(depot_cell)):
		return false
	var hq := _mouse_to_cell(_hq_position())
	var seen: Dictionary = {_key(hq): true}
	var open: Array[Vector2i] = [hq]
	var cursor := 0
	while cursor < open.size():
		var tile := open[cursor]
		cursor += 1
		for offset in CARDINALS:
			var neighbor: Vector2i = tile + offset
			var key := _key(neighbor)
			if seen.has(key) or blocked.has(key):
				continue
			if neighbor == depot_cell:
				if tile != hq:
					return true
				continue
			if roads.has(key) and _can_enter(neighbor):
				seen[key] = true
				open.append(neighbor)
	return false


func _update_supply_status() -> void:
	depot_route_live = _depot_has_supply()
	depot_road_present = depot_route_live or _depot_has_supply(true)


func _economy_tick() -> void:
	economy_ticks += 1
	_update_supply_status()
	if depot_route_live:
		resources["cash"] = float(resources["cash"]) + DEPOT_CASH_PER_TICK
		resources["steel"] = float(resources["steel"]) + DEPOT_STEEL_PER_TICK
	var houses := _count_buildings("residential")
	var plants := _count_buildings("power")
	var factories := _count_buildings("industrial")
	var barracks := _count_buildings("barracks")
	var turrets := _count_buildings("turret")
	var powered := _power_supply() >= _power_demand()
	var capacity := 35 + houses * 12
	if houses > 0 and int(resources["population"]) < capacity and economy_ticks % 8 == 0:
		resources["population"] = int(resources["population"]) + 1
	var population := int(resources["population"])
	resources["cash"] = float(resources["cash"]) + population * 0.4 - plants * 2.0 - factories * 1.0 - barracks * 1.0 - turrets * 0.5
	if powered and factories > 0 and population >= 10:
		resources["steel"] = float(resources["steel"]) + factories * 2.0
	if not powered:
		message = "Power shortfall: build another power plant."
	_refresh_hud()


func _production_tick() -> void:
	if _count_buildings("barracks") == 0 or barracks_accumulator < 8.0:
		return
	if _power_supply() < _power_demand():
		barracks_accumulator = 7.0
		return
	var exit := _barracks_exit()
	if exit != NO_CELL and float(resources["cash"]) >= 90.0 and float(resources["steel"]) >= 55.0 and int(resources["population"]) >= 3:
		resources["cash"] = float(resources["cash"]) - 90.0
		resources["steel"] = float(resources["steel"]) - 55.0
		resources["population"] = int(resources["population"]) - 3
		_spawn_unit("blue", _cell_center(exit), 60.0, 58.0, 115.0, 13.0)
		barracks_accumulator = 0.0
		message = "Tank produced."
		_refresh_hud()
	else:
		barracks_accumulator = 7.0


func _start_wave() -> void:
	if wave >= MAX_WAVES or game_over or wave != waves_cleared or _count_team("enemy") > 0:
		return
	wave += 1
	wave_accumulator = 0.0
	var count := 3 + wave * 2
	for i in range(count):
		var edge := Vector2i(map_width, rng.randi_range(1, map_height - 2))
		if rng.randi_range(0, 1) == 0:
			edge = Vector2i(rng.randi_range(int(map_width / 2), map_width - 2), map_height)
		_spawn_unit("enemy", _cell_center(edge), 45.0, 42.0, 70.0, 8.0)
	message = "Raid wave %d of %d incoming (%d attackers)." % [wave, MAX_WAVES, count]
	_refresh_hud()


func _spawn_unit(team: String, position: Vector2, hp: float, speed: float, attack_range: float, damage: float) -> void:
	units.append({"id": unit_id_counter, "team": team, "position": position, "hp": hp, "max_hp": hp, "speed": speed, "range": attack_range, "damage": damage, "cooldown": 0.0, "destination": NO_CELL})
	unit_id_counter += 1
	queue_redraw()


func _spawn_friendly() -> void:
	if game_over:
		return
	var exit := _barracks_exit()
	if _first_building("barracks") == "":
		message = "Build barracks before spawning a tank."
	elif exit == NO_CELL:
		message = "The barracks exits are blocked."
	elif _power_supply() < _power_demand():
		message = "The barracks needs power."
	elif float(resources["cash"]) < 90 or float(resources["steel"]) < 55 or int(resources["population"]) < 3:
		message = "Tank requires $90, 55 steel and 3 population."
	else:
		resources["cash"] = float(resources["cash"]) - 90.0
		resources["steel"] = float(resources["steel"]) - 55.0
		resources["population"] = int(resources["population"]) - 3
		_spawn_unit("blue", _cell_center(exit), 60.0, 58.0, 115.0, 13.0)
		message = "Tank deployed."
	_refresh_hud()


func _update_units(delta: float) -> void:
	var dead_ids: Array[int] = []
	for unit in units:
		unit["cooldown"] = maxf(0.0, float(unit["cooldown"]) - delta)
		var opponents := _opponents(unit["team"])
		var target: Dictionary = {}
		var nearest := INF
		for other in opponents:
			var distance: float = unit["position"].distance_to(other["position"])
			if distance < nearest:
				nearest = distance
				target = other
		if not target.is_empty() and nearest <= float(unit["range"]):
			if float(unit["cooldown"]) <= 0.0:
				target["hp"] = float(target["hp"]) - float(unit["damage"])
				unit["cooldown"] = 0.8
				if float(target["hp"]) <= 0.0:
					dead_ids.append(int(target["id"]))
		elif unit["team"] == "enemy":
			_update_raider(unit, delta)
		elif unit["team"] == "blue" and unit["destination"] != NO_CELL:
			_update_order(unit, delta)
	if not dead_ids.is_empty():
		var kept: Array[Dictionary] = []
		for unit in units:
			if not dead_ids.has(int(unit["id"])) and float(unit["hp"]) > 0.0:
				kept.append(unit)
		units = kept
	if float(resources["city_hp"]) <= 0.0:
		resources["city_hp"] = 0.0
		game_over = true
		message = "The city has fallen."


func _update_turrets(delta: float) -> void:
	if _power_supply() < _power_demand():
		return
	for key in buildings.keys():
		var building: Dictionary = buildings[key]
		if building["kind"] != "turret":
			continue
		building["cooldown"] = maxf(0.0, float(building.get("cooldown", 0.0)) - delta)
		if float(building["cooldown"]) > 0.0:
			continue
		var turret_pos := _cell_center(Vector2i(int(building["x"]), int(building["y"])))
		var target: Dictionary = {}
		var closest := 145.0
		for unit in units:
			if unit["team"] != "enemy" or float(unit["hp"]) <= 0.0:
				continue
			var d: float = turret_pos.distance_to(unit["position"])
			if d < closest:
				closest = d
				target = unit
		if not target.is_empty():
			target["hp"] = float(target["hp"]) - 10.0
			building["cooldown"] = 0.7
			if float(target["hp"]) <= 0.0:
				var survivors: Array[Dictionary] = []
				for unit in units:
					if int(unit["id"]) != int(target["id"]):
						survivors.append(unit)
				units = survivors


func _select_unit(mouse_pos: Vector2) -> void:
	selected_unit_id = -1
	var closest := 22.0
	for unit in units:
		if unit["team"] != "blue":
			continue
		var distance: float = mouse_pos.distance_to(unit["position"])
		if distance < closest:
			closest = distance
			selected_unit_id = int(unit["id"])
	message = "Tank selected." if selected_unit_id >= 0 else "No friendly tank at that position."
	_refresh_hud()
	queue_redraw()


func _order_selected(cell: Vector2i) -> void:
	if selected_unit_id < 0:
		message = "Select a friendly tank first."
		_refresh_hud()
		return
	var unit := _find_unit(selected_unit_id)
	if unit.is_empty():
		return
	_ensure_navigation()
	var route := _route_to(_mouse_to_cell(unit["position"]), cell)
	if route.is_empty():
		message = "No clear route to that tile."
	else:
		unit["destination"] = cell
		_set_route(unit, route)
		message = "Tank ordered to new position."
	_refresh_hud()


func _can_enter(cell: Vector2i) -> bool:
	return _inside_map(cell) and not buildings.has(_key(cell))


func _barracks_exit() -> Vector2i:
	for key in buildings.keys():
		if buildings[key]["kind"] == "barracks":
			var cell := _key_to_cell(key)
			for offset: Vector2i in CARDINALS:
				if _can_enter(cell + offset):
					return cell + offset
	return NO_CELL


func _ensure_navigation() -> void:
	if not navigation_dirty:
		return
	navigation = AStarGrid2D.new()
	navigation.region = Rect2i(0, 0, map_width, map_height)
	navigation.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	navigation.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	navigation.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	navigation.update()
	for key in buildings:
		navigation.set_point_solid(_key_to_cell(key))
	navigation_dirty = false
	navigation_revision += 1


func _route_to(start: Vector2i, goal: Vector2i, partial: bool = false) -> Array[Vector2i]:
	if not _inside_map(start) or not _can_enter(goal):
		return []
	if _can_enter(start):
		return navigation.get_id_path(start, goal, partial)
	# Legacy saves can have tanks inside their barracks. Let them exit through one open side.
	var best: Array[Vector2i] = []
	for offset: Vector2i in CARDINALS:
		var exit := start + offset
		if not _can_enter(exit):
			continue
		var route := navigation.get_id_path(exit, goal, partial)
		if _better_route(route, best, goal):
			best = route
	return best


func _better_route(route: Array[Vector2i], best: Array[Vector2i], target: Vector2i) -> bool:
	if route.is_empty():
		return false
	if best.is_empty():
		return true
	var distance := (route.back() as Vector2i).distance_squared_to(target)
	var old_distance := (best.back() as Vector2i).distance_squared_to(target)
	return distance < old_distance or (distance == old_distance and route.size() < best.size())


func _set_route(unit: Dictionary, route: Array[Vector2i]) -> void:
	unit["route"] = route
	unit["route_index"] = 0
	unit["route_revision"] = navigation_revision


func _advance_route(unit: Dictionary, distance: float) -> void:
	var route: Array = unit.get("route", [])
	var index := int(unit.get("route_index", 0))
	var pos: Vector2 = unit["position"]
	while index < route.size():
		var waypoint := _cell_center(route[index])
		var segment := pos.distance_to(waypoint)
		if segment > distance:
			pos = pos.move_toward(waypoint, distance)
			break
		pos = waypoint
		distance -= segment
		index += 1
	unit["position"] = pos
	unit["route_index"] = index


func _update_order(unit: Dictionary, delta: float) -> void:
	_ensure_navigation()
	if int(unit.get("route_revision", -1)) != navigation_revision:
		_set_route(unit, _route_to(_mouse_to_cell(unit["position"]), unit["destination"]))
		if unit["route"].is_empty() and int(unit["id"]) == selected_unit_id:
			message = "Tank waiting for a clear route."
	_advance_route(unit, float(unit["speed"]) * delta)
	if not unit["route"].is_empty() and int(unit["route_index"]) >= unit["route"].size():
		unit["destination"] = NO_CELL
		unit["route"] = []


func _update_raider(unit: Dictionary, delta: float) -> void:
	var start := _mouse_to_cell(unit["position"])
	if not _inside_map(start):
		var entry := start.clamp(Vector2i.ZERO, Vector2i(map_width - 1, map_height - 1))
		# Enter orthogonally at the border, or breach its building if the tile is sealed.
		var outside := entry
		if start.x < 0 or start.x >= map_width:
			outside.x = -1 if start.x < 0 else map_width
		else:
			outside.y = -1 if start.y < 0 else map_height
		var pos: Vector2 = unit["position"]
		var anchor := _cell_center(outside)
		var horizontal_entry := outside.x != entry.x
		var lateral_anchor := Vector2(pos.x, anchor.y) if horizontal_entry else Vector2(anchor.x, pos.y)
		if not pos.is_equal_approx(lateral_anchor):
			unit["position"] = pos.move_toward(lateral_anchor, float(unit["speed"]) * delta)
			return
		if _can_enter(entry):
			unit["position"] = pos.move_toward(_cell_center(entry), float(unit["speed"]) * delta)
			unit["route_revision"] = -1
		else:
			_raid_attack(unit, entry)
		return

	_ensure_navigation()
	var hq := _mouse_to_cell(_hq_position()).clamp(Vector2i.ZERO, Vector2i(map_width - 1, map_height - 1))
	if int(unit.get("route_revision", -1)) != navigation_revision:
		var best: Array[Vector2i] = []
		for offset: Vector2i in CARDINALS:
			var route := _route_to(start, hq + offset, true)
			if _better_route(route, best, hq):
				best = route
		# All four HQ neighbours can themselves be solid. Find a reachable wall to breach.
		if best.is_empty():
			for offset: Vector2i in CARDINALS:
				var wall := hq + offset
				for approach: Vector2i in CARDINALS:
					var route := _route_to(start, wall + approach, true)
					if _better_route(route, best, hq):
						best = route
		_set_route(unit, best)
	_advance_route(unit, float(unit["speed"]) * delta)
	var tile := _mouse_to_cell(unit["position"])
	if int(unit["route_index"]) >= unit["route"].size():
		var target := NO_CELL
		for offset: Vector2i in CARDINALS:
			var neighbor := tile + offset
			if neighbor == hq:
				target = hq
				break
			if buildings.has(_key(neighbor)) and (target == NO_CELL or neighbor.distance_squared_to(hq) < target.distance_squared_to(hq)):
				target = neighbor
		if target != NO_CELL:
			_raid_attack(unit, target)


func _raid_attack(unit: Dictionary, cell: Vector2i) -> void:
	if float(unit["cooldown"]) > 0.0:
		return
	if cell == _mouse_to_cell(_hq_position()):
		resources["city_hp"] = float(resources["city_hp"]) - float(unit["damage"])
	else:
		var key := _key(cell)
		if not buildings.has(key):
			return
		buildings[key]["hp"] = float(buildings[key].get("hp", 100.0)) - float(unit["damage"])
		if float(buildings[key]["hp"]) <= 0.0:
			buildings.erase(key)
			navigation_dirty = true
	unit["cooldown"] = 1.0


func _open_file_dialog(save: bool) -> void:
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.current_file = "%s-city.json" % city_name.to_lower().replace(" ", "-")
	file_dialog.popup_centered(Vector2i(760, 520))


func _on_file_selected(path: String) -> void:
	if file_dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
		_save_city(path)
	else:
		_load_city(path)


func _save_city(path: String) -> void:
	var road_data: Array[Dictionary] = []
	for key in roads.keys():
		var pos := _key_to_cell(key)
		road_data.append({"x": pos.x, "y": pos.y})
	var building_data: Array[Dictionary] = []
	for key in buildings.keys():
		building_data.append(buildings[key].duplicate(true))
	var unit_data: Array[Dictionary] = []
	for unit in units:
		var saved_position: Vector2 = unit["position"] - MAP_ORIGIN + SAVED_UNIT_ORIGIN
		unit_data.append({"id": unit["id"], "team": unit["team"], "x": saved_position.x, "y": saved_position.y, "hp": unit["hp"]})
	var state := {
		"schemaVersion": 2, "cityId": city_id, "name": city_name,
		"width": map_width, "height": map_height, "roads": road_data,
		"buildings": building_data, "units": unit_data,
		"resources": resources, "wave": wave, "openingGuide": guide_default_city, "siege": {
			"wavesCleared": waves_cleared, "rebuildElapsed": wave_accumulator,
			"economyTicks": economy_ticks
		}
	}
	if depot_cell != NO_CELL:
		state["depot"] = {"x": depot_cell.x, "y": depot_cell.y, "owned": depot_owned}
	# Keep schema 2 shared layout fields stable; depot metadata is optional.
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		message = "Could not write city file: %s" % error_string(FileAccess.get_open_error())
	else:
		file.store_string(JSON.stringify(state, "\t"))
		message = "City saved: %s" % path.get_file()
	_refresh_hud()


func _load_city(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		message = "Could not open city file."
		_refresh_hud()
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if not (parsed is Dictionary) or not [1, 2].has(int(parsed.get("schemaVersion", 0))):
		message = "Unsupported city file. Expected layout schema version 1 or 2."
		_refresh_hud()
		return
	var data: Dictionary = parsed
	_clear_session()
	map_width = clampi(int(data.get("width", DEFAULT_WIDTH)), 8, 96)
	map_height = clampi(int(data.get("height", DEFAULT_HEIGHT)), 8, 96)
	city_id = str(data.get("cityId", "cityfront-import"))
	city_name = str(data.get("name", "Imported City"))
	if int(data["schemaVersion"]) == 1:
		for tile in data.get("tiles", []):
			var pos := Vector2i(int(tile.get("x", -1)), int(tile.get("y", -1)))
			var kind := _normalize_kind(str(tile.get("kind", "")))
			if not _inside_map(pos):
				continue
			if kind == "road":
				roads[_key(pos)] = true
			elif BUILDING_COLORS.has(kind):
				_add_building(pos, kind, false)
	else:
		for road in data.get("roads", []):
			var road_pos := Vector2i(int(road.get("x", -1)), int(road.get("y", -1)))
			if _inside_map(road_pos):
				roads[_key(road_pos)] = true
		for building in data.get("buildings", []):
			var bpos := Vector2i(int(building.get("x", -1)), int(building.get("y", -1)))
			var bkind := str(building.get("kind", ""))
			if _inside_map(bpos) and BUILDING_COLORS.has(bkind):
				buildings[_key(bpos)] = building
		var saved_resources = data.get("resources", {})
		if saved_resources is Dictionary:
			for resource in INITIAL_RESOURCES:
				if typeof(saved_resources.get(resource)) in [TYPE_FLOAT, TYPE_INT]:
					resources[resource] = saved_resources[resource]
		wave = clampi(int(data.get("wave", 0)), 0, MAX_WAVES)
		for unit_data in data.get("units", []):
			var team := str(unit_data.get("team", "blue"))
			var hp := float(unit_data.get("hp", 45.0))
			var loaded_position := Vector2(float(unit_data.get("x", 0)), float(unit_data.get("y", 0))) - SAVED_UNIT_ORIGIN + MAP_ORIGIN
			_spawn_unit(team, loaded_position, hp, 58.0 if team == "blue" else 42.0, 115.0 if team == "blue" else 70.0, 13.0 if team == "blue" else 8.0)
		var legacy_cleared := wave if _count_team("enemy") == 0 else maxi(0, wave - 1)
		var siege = data.get("siege", {})
		if not siege is Dictionary:
			siege = {}
		waves_cleared = clampi(int(siege.get("wavesCleared", legacy_cleared)), 0, wave)
		wave_accumulator = clampf(float(siege.get("rebuildElapsed", 0.0)), 0.0, REBUILD_SECONDS)
		economy_ticks = maxi(0, int(siege.get("economyTicks", 0)))
	_ensure_headquarters()
	guide_default_city = int(data["schemaVersion"]) == 2 and data.get("openingGuide", false) == true and map_width == DEFAULT_WIDTH and map_height == DEFAULT_HEIGHT
	var depot = data.get("depot")
	if int(data["schemaVersion"]) == 2 and depot is Dictionary:
		if typeof(depot.get("x")) in [TYPE_FLOAT, TYPE_INT] and typeof(depot.get("y")) in [TYPE_FLOAT, TYPE_INT]:
			var loaded_cell := Vector2i(int(depot["x"]), int(depot["y"]))
			if _inside_map(loaded_cell) and not buildings.has(_key(loaded_cell)):
				depot_cell = loaded_cell
				depot_owned = depot.get("owned", false) == true
				_update_supply_status()
	message = "Loaded city layout: %s" % city_name
	if float(resources["city_hp"]) <= 0.0:
		resources["city_hp"] = 0.0
		game_over = true
		message = "The city has fallen."
	elif waves_cleared == MAX_WAVES:
		game_over = true
		message = "City defended. Five waves repelled."
	_refresh_hud()
	queue_redraw()


func _can_mark_building(tile: Vector2i) -> bool:
	if not _inside_map(tile) or tile == depot_cell or buildings.has(_key(tile)):
		return false
	for unit in units:
		if _mouse_to_cell(unit["position"]) == tile:
			return false
	return true


func _pick_guide_tile() -> void:
	guide_tile = NO_CELL
	guide_tool = ""
	if not guide_enabled or not guide_default_city or game_over or mode != "build":
		return
	if wave == 0:
		if _count_buildings("power") == 0:
			guide_tool = "power"
			if _can_mark_building(GUIDE_POWER):
				guide_tile = GUIDE_POWER
			return
		if _count_buildings("industrial") == 0:
			guide_tool = "industrial"
			if _can_mark_building(GUIDE_FACTORY):
				guide_tile = GUIDE_FACTORY
			return
		if _power_supply() < _power_demand():
			return
		if _count_buildings("turret") >= 4 or _count_team("blue") >= 4:
			return
	elif wave != 1 or waves_cleared != 1 or _count_buildings("turret") >= 5:
		return
	guide_tool = "turret"
	for tile: Vector2i in GUIDE_TURRETS:
		if _can_mark_building(tile):
			guide_tile = tile
			break


func _missing_cost(kind: String) -> String:
	var cost: Dictionary = COSTS[kind]
	var cash := maxi(0, ceili(float(cost["cash"]) - float(resources["cash"])))
	var steel := maxi(0, ceili(float(cost["steel"]) - float(resources["steel"])))
	if cash > 0 and steel > 0:
		return "$%d and %d steel" % [cash, steel]
	if cash > 0:
		return "$%d" % cash
	return "%d steel" % steel if steel > 0 else ""


func _guide_placement(kind: String) -> String:
	var destination := "the gold tile" if guide_tile != NO_CELL else "an open tile"
	return "Choose %s, then click %s." % [BUILDING_NAMES[kind], destination]


func _phase_text() -> String:
	if game_over:
		return "VICTORY  •  All five waves repelled." if waves_cleared == MAX_WAVES else "DEFEAT  •  Headquarters fell."
	if wave > waves_cleared:
		return "RAID %d/%d  •  %d raiders remaining. Powered Turrets fire automatically." % [wave, MAX_WAVES, _count_team("enemy")]
	if wave > 0:
		var remaining := ceili(REBUILD_SECONDS - wave_accumulator)
		if guide_tool == "turret":
			var missing := _missing_cost("turret")
			if missing.is_empty():
				return "REBUILD  •  Wave 2 in %ds. %s" % [remaining, _guide_placement("turret")]
			return "REBUILD  •  Wave 2 in %ds. A fifth Turret needs %s more." % [remaining, missing]
		return "REBUILD  •  Wave %d starts in %ds. Build replacements, or start early." % [wave + 1, remaining]
	if _count_buildings("power") == 0:
		return "PREPARE  •  No raid timer. " + (_guide_placement("power") if guide_tool == "power" else "Start by placing a Power Plant.")
	if _count_buildings("industrial") == 0:
		return "PREPARE  •  No raid timer. " + (_guide_placement("industrial") if guide_tool == "industrial" else "Add a Factory to produce steel.")
	if _power_supply() < _power_demand():
		return "PREPARE  •  Power shortfall. Add another Power Plant before the raid."
	if _count_buildings("turret") >= 4 or _count_team("blue") >= 4:
		return "PREPARE  •  Defenses are online. Start Wave 1 when ready."
	if guide_tool == "turret":
		var missing := _missing_cost("turret")
		var count := _count_buildings("turret")
		if missing.is_empty():
			return "PREPARE  •  Turrets %d/4. %s" % [count, _guide_placement("turret")]
		var next := "Wave 1 waits."
		var factories := _count_buildings("industrial")
		if _count_buildings("barracks") == 0 and factories > 0 and int(resources["population"]) >= 10:
			next = "Powered factories make %d steel/s." % (factories * 2)
		return "PREPARE  •  Turrets %d/4. Need %s more for the next Turret. %s" % [count, missing, next]
	return "PREPARE  •  Four powered turrets are a good starting defense. Wave 1 waits for you."


func _depot_text() -> String:
	if depot_cell == NO_CELL:
		return "DEPOT  •  No industrial depot in this imported layout."
	if depot_enemy_present and depot_friendly_present:
		return "DEPOT CONTESTED  •  Clear the raiders from D to capture or resume supply."
	if depot_owned and depot_enemy_present:
		return "DEPOT THREATENED  •  Raiders on D stop supply and can take control."
	if not depot_owned:
		if depot_enemy_present:
			return "DEPOT OCCUPIED  •  Clear the raiders from D before sending a tank to hold it."
		if depot_friendly_present:
			return "DEPOT CAPTURE  •  Keep the tank on D for %.1fs more." % maxf(0.0, DEPOT_CAPTURE_SECONDS - depot_progress)
		if _count_team("blue") == 0:
			return "DEPOT OPTIONAL  •  Powered Barracks auto-build tanks. Then use RTS Mode and move a tank onto D."
		return "DEPOT NEUTRAL  •  In RTS Mode, select a tank, then right-click D. Hold for 2s."
	if depot_route_live:
		return "DEPOT SUPPLY OPEN  •  +$5 and +3 steel/s. A second road can protect against a cut."
	if depot_road_present:
		return "DEPOT SUPPLY CUT  •  Clear raiders from the road or connect a second route."
	return "DEPOT OWNED  •  Build a continuous road between a neighbor of headquarters and a neighbor of D."


func _refresh_hud() -> void:
	_pick_guide_tile()
	if is_instance_valid(guide_button):
		guide_button.disabled = not guide_default_city
		guide_button.text = "Guide: On" if guide_enabled and guide_default_city else "Guide: Off"
		guide_button.tooltip_text = "Show or hide suggested build tiles. You can build elsewhere and start any time." if guide_default_city else "The placement guide is available for a default new city and its saves."
	if is_instance_valid(raid_button):
		raid_button.disabled = game_over or wave != waves_cleared or _count_team("enemy") > 0
		if game_over:
			raid_button.text = "Raid Finished"
			raid_button.tooltip_text = "Start a new city or load a save to play again."
		elif wave > waves_cleared:
			raid_button.text = "Raid Active"
			raid_button.tooltip_text = "Defeat the remaining raiders first."
		else:
			raid_button.text = "Start Wave %d" % (wave + 1)
			raid_button.tooltip_text = "Start now. There is no preparation timer." if wave == 0 else "Start early instead of waiting for the rebuild timer."
	if is_instance_valid(resource_label):
		resource_label.text = "$%d  Steel %d  Pop %d  Power %d/%d  HP %d  Wave %d/%d" % [int(resources["cash"]), int(resources["steel"]), int(resources["population"]), _power_supply(), _power_demand(), int(resources["city_hp"]), wave, MAX_WAVES]
	if is_instance_valid(phase_label):
		phase_label.text = _phase_text()
	if is_instance_valid(depot_label):
		depot_label.text = _depot_text()
	if is_instance_valid(status_label):
		status_label.text = message


func _ensure_headquarters() -> void:
	if _count_buildings("hq") > 0:
		return
	var preferred := Vector2i(mini(7, map_width - 1), mini(8, map_height - 1))
	if _can_enter(preferred):
		_add_building(preferred, "hq", false)
		return
	for y in range(map_height):
		for x in range(map_width):
			var cell := Vector2i(x, y)
			if _can_enter(cell):
				_add_building(cell, "hq", false)
				return
	# A completely full legacy layout still needs a defendable objective.
	_add_building(preferred, "hq", false)


func _mouse_to_cell(point: Vector2) -> Vector2i:
	return Vector2i(floori((point.x - MAP_ORIGIN.x) / CELL), floori((point.y - MAP_ORIGIN.y) / CELL))


func _inside_map(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < map_width and cell.y < map_height


func _cell_center(cell: Vector2i) -> Vector2:
	return MAP_ORIGIN + Vector2(cell.x * CELL + CELL / 2, cell.y * CELL + CELL / 2)


func _key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


func _key_to_cell(key: String) -> Vector2i:
	var parts := key.split(",")
	return Vector2i(int(parts[0]), int(parts[1]))


func _normalize_kind(kind: String) -> String:
	if kind == "house":
		return "residential"
	return kind


func _count_buildings(kind: String) -> int:
	var count := 0
	for building in buildings.values():
		if building["kind"] == kind:
			count += 1
	return count


func _first_building(kind: String) -> String:
	for key in buildings.keys():
		if buildings[key]["kind"] == kind:
			return key
	return ""


func _hq_position() -> Vector2:
	var key := _first_building("hq")
	return _cell_center(_key_to_cell(key)) if key != "" else _cell_center(Vector2i(7, 8))


func _count_team(team: String) -> int:
	var count := 0
	for unit in units:
		if unit["team"] == team:
			count += 1
	return count


func _opponents(team: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var other_team := "enemy" if team == "blue" else "blue"
	for unit in units:
		if unit["team"] == other_team:
			result.append(unit)
	return result


func _find_unit(id: int) -> Dictionary:
	for unit in units:
		if int(unit["id"]) == id:
			return unit
	return {}
