extends SceneTree

var checks := 0
var failures := 0
var elapsed := 0
var realtime := OS.get_environment("CITYFRONT_REALTIME") == "1"
var start_ms := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", label)


func _click(pos: Vector2, mouse_button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	root.push_input(motion, true)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = pos
		click.global_position = pos
		click.pressed = pressed
		click.button_index = mouse_button
		root.push_input(click, true)


func _button_click(button: Button) -> void:
	_click(button.get_global_rect().get_center())


func _build_from_guide(game) -> void:
	var tile: Vector2i = game.guide_tile
	var tool: String = game.guide_tool
	_check(tile != game.NO_CELL and not tool.is_empty(), "guide offers a concrete build action")
	if tile != game.NO_CELL and not tool.is_empty():
		_button_click(game.buttons[tool])
		_click(game._cell_center(tile))


func _wait_second(game) -> void:
	if realtime:
		await create_timer(1.0).timeout
	else:
		for i in range(10):
			game._process(0.1)
	elapsed += 1


func _run() -> void:
	if not realtime:
		root.size = Vector2i(1280, 840)
	var game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	if not realtime:
		game.set_process(false)
		var seed_override := OS.get_environment("CITYFRONT_SEED")
		game.rng.seed = int(seed_override) if seed_override.is_valid_int() else 325
	await process_frame
	await process_frame
	start_ms = Time.get_ticks_msec()
	_check(game.wave == 0 and game.buildings.size() == 2 and game.guide_button.text == "Guide: On", "cold scene starts on the normal new-city layout with guide visible")
	_check(game.resource_label.get_global_rect().end.x <= 1280.0, "guide button and resource panel fit the default desktop")
	_check(game.guide_tool == "power" and "gold tile" in game.phase_label.text, "initial cue points to power plant")
	var first_tile: Vector2i = game.guide_tile
	_button_click(game.guide_button)
	_check(game.guide_tile == game.NO_CELL and game.guide_button.text == "Guide: Off" and not game.raid_button.disabled, "guide can be turned off without locking the raid")
	_button_click(game.guide_button)
	_check(game.guide_tile == first_tile, "turning guide back on recovers the current step")
	_build_from_guide(game)
	_check(game._count_buildings("power") == 1 and game.guide_tool == "industrial", "power step advances to Factory by clicking the painted map cell")
	_build_from_guide(game)
	_check(game._count_buildings("industrial") == 1 and game.guide_tool == "turret", "Factory step advances to powered turret plan")
	_check("40 steel more" in game.phase_label.text, "shortfall tells the player exactly what is missing")
	var first_turret: Vector2i = game.guide_tile
	_build_from_guide(game)
	_check("needs 40 steel more" in game.status_label.text and not game.buildings.has(game._key(first_turret)), "premature click gives concrete feedback without charging")

	while game._count_buildings("turret") < 4 and elapsed < 180:
		if game._missing_cost("turret").is_empty():
			_build_from_guide(game)
		else:
			await _wait_second(game)
	var prep_seconds := elapsed
	_check(game._count_buildings("turret") == 4 and "Start Wave 1" in game.phase_label.text and game.guide_tile == game.NO_CELL, "normal income funds four placements and the HUD signals ready")
	_button_click(game.raid_button)
	_check(game.wave == 1 and game._count_team("enemy") == 5 and game.raid_button.disabled, "player starts real first raid through the normal button")
	while game.waves_cleared < 1 and not game.game_over and elapsed < prep_seconds + 60:
		await _wait_second(game)
	var cleared_seconds := elapsed
	_check(game.waves_cleared == 1 and not game.game_over and "REBUILD" in game.phase_label.text, "four towers clear the unmodified first raid")
	_check("+$80 and +25 steel" in game.status_label.text, "clear credits cash and steel and states the reward")
	_check(game.guide_tool == "turret" and game.guide_tile != game.NO_CELL, "first rebuild offers a fifth turret placement")
	while game.wave == 1 and not game.game_over and elapsed < cleared_seconds + 20 and not game._missing_cost("turret").is_empty():
		await _wait_second(game)
	if game.wave == 1:
		_build_from_guide(game)
	_check(game._count_buildings("turret") == 5, "reward and ongoing income fund the fifth turret before the next wave")
	var fifth_seconds := elapsed
	while game.wave < 2 and not game.game_over and elapsed < cleared_seconds + 23:
		await _wait_second(game)
	_check(game.wave == 2 and "RAID 2/5" in game.phase_label.text, "rebuild clock naturally starts wave 2 without a click")
	var wave_two_seconds := elapsed
	var actual_wall := float(Time.get_ticks_msec() - start_ms) / 1000.0
	print("Cityfront cold start: prep=%ds, wave_1_clear=%ds, fifth_turret=%ds, wave_2_start=%ds, HP=%d, wall=%.2fs, actual_rate=%s." % [prep_seconds, cleared_seconds, fifth_seconds, wave_two_seconds, game.resources["city_hp"], actual_wall, realtime])
	if not realtime:
		while not game.game_over and elapsed < 600:
			await _wait_second(game)
		_check(game.game_over and game.waves_cleared == 5, "the guided layout can win all five waves within ten simulated minutes")
		print("Cityfront guided campaign: end=%ds, waves=%d, HP=%d." % [elapsed, game.waves_cleared, game.resources["city_hp"]])
	print("Cityfront first-city UI: %d/%d checks passed." % [checks - failures, checks])
	quit(1 if failures else 0)
