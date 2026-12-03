extends SceneTree

const SEEDS := [7, 29, 101, 325, 512, 2026, 9991]
const PLANS := ["unpowered", "quick_turrets", "four_turrets", "prepared_turrets", "supply_route_only", "supply_captured"]
const TURRET_TILES := [
	Vector2i(9, 8), Vector2i(8, 10), Vector2i(10, 10),
	Vector2i(10, 6), Vector2i(6, 9), Vector2i(7, 6),
]
const LIMIT_SECONDS := 360


func _initialize() -> void:
	call_deferred("_run")


func _step(game, seconds: int) -> void:
	for i in range(seconds * 10):
		game._process(0.1)


func _build_turrets(game, count: int) -> void:
	for i in range(count):
		game._place(TURRET_TILES[i], "turret")


func _run_opening(plan: String, seed: int) -> void:
	var game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.rng.seed = seed

	var prep := 0
	if plan == "unpowered":
		# This is a negative control, not a recommended build.
		game._place(Vector2i(9, 8), "turret")
		prep = 30
		_step(game, prep)
	else:
		game._place(Vector2i(4, 6), "power")
		game._place(Vector2i(5, 6), "industrial")
		match plan:
			"quick_turrets":
				prep = 100
				_step(game, prep)
				_build_turrets(game, 3)
			"four_turrets", "prepared_turrets":
				prep = 125 if plan == "four_turrets" else 177
				_step(game, prep)
				_build_turrets(game, 4)
			"supply_route_only", "supply_captured":
				prep = 135
				_step(game, 65)
				game._place(Vector2i(11, 10), "barracks")
				_step(game, 1)
				for x in range(7, 14):
					game._place(Vector2i(x, 9), "road")
				if not game.units.is_empty():
					game.selected_unit_id = int(game.units[0]["id"])
					game._order_selected(game.depot_cell if plan == "supply_captured" else game.depot_cell + Vector2i.LEFT)
				for i in range(69):
					_step(game, 1)
					if i % 2 == 0:
						_build_turrets(game, 4)

	var starting_turrets: int = game._count_buildings("turret")
	var starting_tanks: int = game._count_team("blue")
	var starting_steel: int = int(game.resources["steel"])
	var starting_route: int = int(game.depot_route_live)
	game.raid_button.pressed.emit()
	var elapsed := 0
	var supplied_seconds := 0
	while not game.game_over and elapsed < LIMIT_SECONDS:
		_step(game, 1)
		elapsed += 1
		supplied_seconds += int(game.depot_route_live)
		if game.wave > 0 and game.wave == game.waves_cleared:
			match plan:
				"four_turrets", "prepared_turrets":
					_build_turrets(game, 5)
				"supply_route_only", "supply_captured":
					_build_turrets(game, 6)
	var outcome := "timeout"
	if game.game_over:
		outcome = "win" if game.waves_cleared == game.MAX_WAVES else "loss"
	print("%s,%d,%d,%d,%d,%d,%d,%d,%s,%d,%d,%d" % [
		plan, seed, prep, starting_turrets, starting_tanks, starting_steel, starting_route,
		elapsed, outcome, game.waves_cleared, int(game.resources["city_hp"]), supplied_seconds
	])
	game.free()


func _run() -> void:
	print("plan,seed,prep_s,turrets_at_start,tanks_at_start,steel_at_start,route_at_start,raid_s,outcome,waves_cleared,hp,supplied_raid_s")
	for plan in PLANS:
		for seed in SEEDS:
			_run_opening(plan, seed)
	quit()
