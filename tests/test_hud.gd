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


func _click(pos: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	root.push_input(motion, true)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = pos
		click.global_position = pos
		click.button_index = button
		click.pressed = pressed
		root.push_input(click, true)


func _fits(label: Label) -> bool:
	var font: Font = label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= label.size.x


func _render_if_requested(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var output := OS.get_environment("CITYFRONT_SCREENSHOTS")
	if not output.is_empty():
		var image := root.get_texture().get_image()
		_check(image != null and not image.is_empty() and image.save_png(output.path_join(name)) == OK, "real rendered screenshot: " + name)


func _run() -> void:
	root.size = Vector2i(1280, 840)
	var game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	await process_frame
	await process_frame

	_check("No raid timer" in game.phase_label.text and "Power Plant" in game.phase_label.text and game.raid_button.text == "Start Wave 1" and not game.raid_button.disabled, "initial HUD explains the first step and optional wave start")
	_check("auto-build" in game.depot_label.text and "Automatically" in game.buttons["barracks"].tooltip_text, "auto-production is visible before a barracks is built")
	_check(_fits(game.phase_label) and _fits(game.depot_label), "initial guidance fits the default desktop layout")
	_check(game.status_label.get_global_rect().end.y < game.MAP_ORIGIN.y - 7, "the last HUD line does not cover the map/control strip")
	await _render_if_requested("cityfront-01-preparation.png")

	_click(game.buttons["power"].get_global_rect().get_center())
	_click(game._cell_center(Vector2i(4, 6)))
	_check(game._count_buildings("power") == 1 and "Choose Factory" in game.phase_label.text, "real viewport power-tool and map clicks advance the guidance")
	_click(game.buttons["industrial"].get_global_rect().get_center())
	_click(game._cell_center(Vector2i(5, 6)))
	_check(game._count_buildings("industrial") == 1 and "Turrets 0/4" in game.phase_label.text, "factory step recommends a viable opening without blocking experimentation")

	var depot: Vector2i = game.depot_cell
	game._spawn_unit("blue", game._cell_center(depot), 60.0, 0.0, 0.0, 0.0)
	game._process(0.5)
	_check("1.5s" in game.depot_label.text, "depot capture shows countdown")
	game._process(1.5)
	_check("continuous road" in game.depot_label.text, "owned disconnected depot says where to put the road")
	_click(game.buttons["road"].get_global_rect().get_center())
	for x in range(7, 14):
		_click(game._cell_center(Vector2i(x, 9)))
	_check("SUPPLY OPEN" in game.depot_label.text and "+3 steel/s" in game.depot_label.text, "road placement visibly activates the depot")
	_check(_fits(game.depot_label), "connected-route guidance fits")
	await _render_if_requested("cityfront-02-depot-online.png")

	game._spawn_unit("enemy", game._cell_center(Vector2i(10, 9)), 45.0, 0.0, 0.0, 0.0)
	game._economy_tick()
	game._refresh_hud()
	_check("SUPPLY CUT" in game.depot_label.text and "raiders" in game.depot_label.text, "occupied route is distinguished from road not built")
	await _render_if_requested("cityfront-03-route-cut.png")
	game.units.pop_back()
	_click(game._cell_center(Vector2i(10, 9)), MOUSE_BUTTON_RIGHT)
	_check("DEPOT OWNED" in game.depot_label.text and not game.depot_route_live, "road removal returns to connection guidance")

	_click(game.raid_button.get_global_rect().get_center())
	_check(game.wave == 1 and game.raid_button.disabled and "5 raiders remaining" in game.phase_label.text, "real Start Wave button gives active phase and disables duplicate starts")
	for i in range(game.units.size() - 1, -1, -1):
		if game.units[i]["team"] == "enemy":
			game.units.remove_at(i)
	game._process(0.1)
	_check("20s" in game.phase_label.text and game.raid_button.text == "Start Wave 2" and not game.raid_button.disabled, "rebuild phase exposes countdown and early start")
	game.resources["city_hp"] = 0.0
	game._process(0.1)
	_check("DEFEAT" in game.phase_label.text and game.raid_button.disabled, "terminal defeat is unmistakable")

	var path := "user://cityfront-hud-%d.json" % OS.get_process_id()
	game._reset_city()
	game._save_city(path)
	game._load_city(path)
	_check(not game.guide_button.disabled and game.guide_tile == game.GUIDE_POWER, "a saved new city reopens with its current placement guide")
	var legacy := FileAccess.open(path, FileAccess.WRITE)
	var legacy_position: Vector2 = game._cell_center(Vector2i(12, 8)) - game.MAP_ORIGIN + game.SAVED_UNIT_ORIGIN
	legacy.store_string(JSON.stringify({"schemaVersion": 2, "units": [{"team": "blue", "x": legacy_position.x, "y": legacy_position.y}]}))
	legacy.close()
	game._load_city(path)
	_check(game.guide_button.disabled and game.guide_tile == game.NO_CELL, "legacy layout receives no unwanted placement markers")
	_check(game.units[0]["position"] == game._cell_center(Vector2i(12, 8)), "old v2 unit still loads onto its exact original tile")
	game._save_city(path)
	var saved := JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary
	_check(saved["units"][0]["y"] == legacy_position.y, "published v2 unit coordinates remain unchanged")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Cityfront HUD: %d/%d checks passed." % [checks - failures, checks])
	quit(1 if failures else 0)
