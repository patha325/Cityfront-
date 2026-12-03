extends SceneTree

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", label)


func _click(game, point: Vector2, button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = button
	event.pressed = true
	game._unhandled_input(event)


func _run() -> void:
	var game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game._toggle_mode()

	# Run the same map clicks as the actual RTS UI and drive the game update loop.
	var start := Vector2i(4, 5)
	var goal := Vector2i(8, 5)
	var blocker := Vector2i(6, 5)
	game._add_building(blocker, "residential", false)
	game._spawn_unit("blue", game._cell_center(start), 60.0, 58.0, 115.0, 13.0)
	var tank: Dictionary = game.units[0]
	_click(game, tank["position"], MOUSE_BUTTON_LEFT)
	_click(game, game._cell_center(goal), MOUSE_BUTTON_RIGHT)
	var initial: Array = tank.get("route", [])
	_check(game.selected_unit_id == tank["id"], "mouse input selects the tank")
	_check(initial.size() == 7 and not initial.has(blocker), "A* takes a shortest cardinal detour")
	_check(initial.front() == start and initial.back() == goal, "route starts and ends at commanded tiles")
	_click(game, game._cell_center(blocker), MOUSE_BUTTON_RIGHT)
	_check("No clear route" in game.message and tank["destination"] == goal, "blocked orders do not clobber valid movement")
	var next_tile: Vector2i = initial[1]
	game._place(next_tile, "residential")
	game._update_units(0.1)
	_check(not tank["route"].has(next_tile), "construction on a planned route triggers replanning")
	var crossed_solid := false
	for i in range(120):
		game._update_units(0.05)
		if not game._can_enter(game._mouse_to_cell(tank["position"])):
			crossed_solid = true
	_check(not crossed_solid and tank["position"] == game._cell_center(goal), "tank arrives without entering solid tiles or overshooting")
	_check(tank["destination"] == game.NO_CELL, "arriving clears the command")
	game._place(goal, "residential")
	_check(not game.buildings.has(game._key(goal)), "construction cannot trap a unit in its current tile")

	# Existing v2 saves may hold tanks inside a barracks; they must still be able to move.
	var barracks := Vector2i(12, 4)
	game._add_building(Vector2i(14, 4), "power", false)
	game._add_building(barracks, "barracks", false)
	for offset: Vector2i in game.CARDINALS:
		game._add_building(barracks + offset, "residential", false)
	var old_cash: float = game.resources["cash"]
	game._spawn_friendly()
	_check(game.units.size() == 1 and game.resources["cash"] == old_cash, "sealed barracks does not consume deployment resources")
	game._bulldoze(barracks + Vector2i.RIGHT)
	game._spawn_friendly()
	_check(game.units.size() == 2 and game.units[1]["position"] == game._cell_center(barracks + Vector2i.RIGHT), "demolishing a wall frees an actual spawn tile")
	game._spawn_unit("blue", game._cell_center(barracks), 60.0, 58.0, 115.0, 13.0)
	var legacy_tank: Dictionary = game.units[2]
	var legacy_goal := barracks + Vector2i(3, 0)
	_click(game, legacy_tank["position"], MOUSE_BUTTON_LEFT)
	_click(game, game._cell_center(legacy_goal), MOUSE_BUTTON_RIGHT)
	for i in range(60):
		game._update_units(0.05)
	_check(legacy_tank["position"] == game._cell_center(legacy_goal), "legacy tank exits its solid barracks tile")

	# A complete wall must not neutralize all raids; attackers breach it before hurting HQ.
	game.units.clear()
	var hq: Vector2i = game._mouse_to_cell(game._hq_position())
	for offset: Vector2i in game.CARDINALS:
		game._add_building(hq + offset, "residential", false)
	game._spawn_unit("enemy", game._cell_center(Vector2i(game.map_width, hq.y)), 45.0, 42.0, 70.0, 50.0)
	var raider: Dictionary = game.units[0]
	var raider_crossed_solid := false
	for i in range(700):
		game._update_units(0.05)
		var tile: Vector2i = game._mouse_to_cell(raider["position"])
		if game._inside_map(tile) and not game._can_enter(tile):
			raider_crossed_solid = true
		if game.resources["city_hp"] < 100.0:
			break
	_check(game.resources["city_hp"] < 100.0, "raider enters map and breaches sealed HQ")
	_check(not raider_crossed_solid, "raider never walks through a standing building")
	var walls_remaining := 0
	for offset: Vector2i in game.CARDINALS:
		if game.buildings.has(game._key(hq + offset)):
			walls_remaining += 1
	_check(walls_remaining == 3, "one wall is destroyed before the HQ is attacked")

	print("Cityfront navigation: %d/%d checks passed." % [checks - failures, checks])
	quit(1 if failures else 0)
