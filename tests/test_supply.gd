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


func _click(game, tile: Vector2i, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = game._cell_center(tile)
	event.button_index = button
	event.pressed = true
	game._unhandled_input(event)


func _build(game, tile: Vector2i, kind: String) -> void:
	game.buttons[kind].pressed.emit()
	_click(game, tile)


func _step(game, seconds: float) -> void:
	for i in range(roundi(seconds * 10)):
		game._process(0.1)


func _run() -> void:
	var game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	var depot: Vector2i = game.depot_cell
	_build(game, Vector2i(4, 6), "power")
	_build(game, Vector2i(5, 6), "industrial")
	_step(game, 65)
	_build(game, Vector2i(11, 10), "barracks")
	_step(game, 1)
	_check(game._count_team("blue") == 1, "the opening economy can deploy a tank without depot income")
	var tank: Dictionary = game.units[0]
	game._toggle_mode()
	_click(game, game._mouse_to_cell(tank["position"]))
	_click(game, depot, MOUSE_BUTTON_RIGHT)
	for i in range(100):
		_step(game, 0.1)
		if game._mouse_to_cell(tank["position"]) == depot:
			break
	_check(game._mouse_to_cell(tank["position"]) == depot and not game.depot_owned, "normal RTS move reaches the neutral depot without instant capture")
	_step(game, 2)
	_check(game.depot_owned and not game.depot_route_live, "holding depot captures it but roads are required for income")
	game._toggle_mode()
	_build(game, depot, "turret")
	_check(not game.buildings.has(game._key(depot)), "depot stays passable for both teams")
	for x in range(7, 14):
		_build(game, Vector2i(x, 9), "road")
	var before: float = game.resources["steel"]
	game._economy_tick()
	_check(game.depot_route_live and game.resources["steel"] - before == 5.0, "linked depot adds 3 steel per tick on top of the factory's 2")
	var cut := Vector2i(10, 9)
	_click(game, cut, MOUSE_BUTTON_RIGHT)
	before = game.resources["steel"]
	game._economy_tick()
	_check(not game.depot_route_live and game.resources["steel"] - before == 2.0, "a missing link immediately ends the bonus on the next tick")
	_build(game, cut, "road")
	game._spawn_unit("enemy", game._cell_center(cut), 45.0, 0.0, 0.0, 0.0)
	before = game.resources["steel"]
	game._economy_tick()
	_check(not game.depot_route_live and game.resources["steel"] - before == 2.0, "enemy occupation cuts the route without removing the roads")
	for x in range(9, 12):
		_build(game, Vector2i(x, 10), "road")
	_check(not game._depot_has_supply(), "a building in the alternative route prevents it from connecting")
	for tile in [Vector2i(9, 8), Vector2i(10, 8), Vector2i(11, 8)]:
		_build(game, tile, "road")
	game._economy_tick()
	_check(game.depot_route_live, "a real alternate route carries supplies around an occupied tile")
	var enemy: Dictionary = game.units.back()
	enemy["position"] = game._cell_center(depot)
	game._update_depot_capture(2.0)
	_check(game.depot_owned and not game._depot_has_supply(), "contested depot retains owner but sends no income")
	tank["position"] = game._cell_center(Vector2i(12, 8))
	game._update_depot_capture(1.0)
	_check(game.depot_owned, "enemy occupation does not flip ownership instantly")
	game._update_depot_capture(1.0)
	_check(not game.depot_owned, "unopposed enemy capture removes control")
	enemy["position"] = game._cell_center(cut)
	tank["position"] = game._cell_center(depot)
	game._update_depot_capture(2.0)
	_check(game.depot_owned and game.depot_route_live, "a tank can recapture and reopen the connected depot")
	var save := "user://cityfront-depot-test-%d.json" % OS.get_process_id()
	game._save_city(save)
	game._reset_city()
	_check(not game.depot_owned, "reset returns the default site to neutral")
	game._load_city(save)
	_check(game.depot_cell == depot and game.depot_owned and game.depot_route_live, "v2 round trip preserves depot ownership and derives the route")
	var legacy := FileAccess.open(save, FileAccess.WRITE)
	legacy.store_string(JSON.stringify({"schemaVersion": 2, "roads": [], "buildings": []}))
	legacy.close()
	game._load_city(save)
	_check(game.depot_cell == game.NO_CELL and not game.depot_owned and not game.depot_route_live, "older v2 layouts do not acquire a surprise depot")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save))

	print("Cityfront supply: %d/%d checks passed." % [checks - failures, checks])
	quit(1 if failures else 0)
