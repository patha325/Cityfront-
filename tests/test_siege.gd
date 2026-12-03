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


func _step(game, seconds: float) -> void:
	for i in range(roundi(seconds * 10)):
		game._process(0.1)


func _build(game, tile: Vector2i, kind: String) -> void:
	game.buttons[kind].pressed.emit()
	var click := InputEventMouseButton.new()
	click.position = game._cell_center(tile)
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	game._unhandled_input(click)


func _run() -> void:
	var game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.rng.seed = 325

	_step(game, 47)
	_check(game.wave == 0 and not game.game_over, "opening is safe until Start Raid")
	_build(game, Vector2i(5, 6), "industrial")
	var steel: float = game.resources["steel"]
	_step(game, 5)
	_check(game.resources["steel"] == steel, "unpowered factory makes no steel")
	_build(game, Vector2i(4, 6), "power")
	_step(game, 25)
	_check(game.resources["steel"] == steel - 60.0 + 50.0, "power and factory together produce steel")
	_build(game, Vector2i(9, 8), "turret")
	_check(game._count_buildings("turret") == 1, "build UI converts collected steel into a defense")
	_build(game, Vector2i(12, 12), "residential")
	game._bulldoze(Vector2i(7, 8))
	_check(game._count_buildings("hq") == 1, "headquarters cannot be removed by the player")
	_step(game, 100)
	for tile in [Vector2i(8, 10), Vector2i(10, 10), Vector2i(10, 6)]:
		_build(game, tile, "turret")
	_check(game._count_buildings("turret") == 4, "a powered factory finances four defenses")
	game.raid_button.pressed.emit()
	game.raid_button.pressed.emit()
	_check(game.wave == 1 and game._count_team("enemy") == 5 and game.raid_button.disabled, "raid button cannot stack waves")
	for i in range(450):
		_step(game, 0.1)
		if game.waves_cleared > 0 or game.game_over:
			break
	_check(game.waves_cleared == 1 and not game.game_over, "first wave plays through and clears")
	_step(game, 5)
	_check(game.wave == 1 and game.wave_accumulator > 4.9 and not game.raid_button.disabled, "rebuild window starts after the last attacker")
	var save := "user://cityfront-test-%d.json" % OS.get_process_id()
	game._save_city(save)
	game.new_city_dialog.confirmed.emit()
	_check(game.wave == 0 and game.units.is_empty() and game._count_buildings("turret") == 0, "new city reinitializes map and mission")
	game._load_city(save)
	_check(game.waves_cleared == 1 and game.wave_accumulator > 4.9 and game._count_buildings("turret") == 4, "save/load restores rebuild phase, map, and defenses")
	_build(game, Vector2i(6, 9), "turret")
	_check(game._count_buildings("turret") == 5, "wave reward finances a reinforcement during rebuilding")
	_step(game, 300)
	print("Prepared city: ", game.waves_cleared, " waves cleared; ", game.resources["city_hp"], " HP.")
	_check(game.game_over and game.waves_cleared == 5 and game.resources["city_hp"] > 0.0, "five powered turrets win all five waves via the actual game loop")
	game._save_city(save)
	game._reset_city()
	game._load_city(save)
	_check(game.game_over and "defended" in game.message, "terminal victory survives save/load")

	game._reset_city()
	var old_cash: float = game.resources["cash"]
	game._add_building(Vector2i(9, 9), "barracks", false)
	game._spawn_friendly()
	_check(game.units.is_empty() and game.resources["cash"] == old_cash, "unpowered barracks cannot charge for a manual deployment")
	game._add_building(Vector2i(7, 9), "turret", false)
	game.raid_button.pressed.emit()
	_step(game, 80)
	_check(game.game_over and game.resources["city_hp"] == 0.0 and game.waves_cleared == 0, "undefended city loses wave one; unpowered turret never rescues it")
	var old_buildings: int = game.buildings.size()
	_build(game, Vector2i(7, 7), "power")
	_check(game.buildings.size() == old_buildings, "end-of-game input cannot change the city")
	game._save_city(save)
	game._reset_city()
	game._load_city(save)
	_check(game.game_over and "fallen" in game.message, "terminal defeat survives save/load")

	var legacy := FileAccess.open(save, FileAccess.WRITE)
	legacy.store_string(JSON.stringify({"schemaVersion": 1, "width": 24, "height": 18, "tiles": [{"x": 4, "y": 4, "kind": "road"}]}))
	legacy.close()
	game._load_city(save)
	_check(not game.game_over and game.wave == 0 and game.map_width == 24 and game._count_buildings("hq") == 1 and game.roads.has("4,4"), "legacy shared map imports with clean mission state and HQ")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save))

	print("Cityfront siege: %d/%d checks passed." % [checks - failures, checks])
	quit(1 if failures else 0)
