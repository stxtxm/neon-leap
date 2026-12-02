extends SceneTree
## Soak test headless : simule une longue course avec un bot qui saute,
## glisse et dévie selon les obstacles à venir. Vérifie que le sol ondulant,
## les collisions et les bonus tiennent sur la durée.
## Usage : godot --headless --path . --script res://tests/soak.gd [secondes]

const MAIN_SCENE := preload("res://scenes/Main.tscn")
const Wave = preload("res://scripts/wave.gd")

var seconds := 60.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		seconds = float(args[0])
	_run()


func _run() -> void:
	var main := MAIN_SCENE.instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()

	var frames := int(seconds * 60.0)
	var deaths := 0
	var coins0 := 0
	var last_state: int = main.state
	var max_dist := 0.0
	var grounded_err := 0.0

	for i in frames:
		_bot(main)
		main._process(1.0 / 60.0)
		if main.runner.grounded and main.runner.alive:
			var g: float = Wave.ground_at(-main.runner.position.z)
			grounded_err = maxf(grounded_err,
				absf(main.runner.position.y - g))
		if main.state != last_state:
			if main.state == 3:  # DEAD
				deaths += 1
				main.start_game()
			last_state = int(main.state)
		max_dist = maxf(max_dist, main.distance)
	coins0 = main.coins

	print("SOAK dist_max=%.0f m score=%d coins=%d deaths=%d grounded_err=%.3f state=%d" % [
		max_dist, main.score, coins0, deaths, grounded_err, main.state])
	_expect(max_dist > seconds * 8.0, "course avance à vitesse normale")
	_expect(grounded_err < 0.15, "le surfeur colle au sol ondulant")
	_expect(coins0 > 0, "pièces ramassées")
	_expect(deaths <= int(seconds / 15.0), "bot survit raisonnablement")
	main.free()
	quit(0)


## Bot minimal : regarde l'obstacle le plus proche devant et réagit.
func _bot(main: Node) -> void:
	var runner = main.runner
	if not runner.alive or main.state != 1:
		return

	# Faille dans le sol : sauter si le vide arrive.
	if main.track.has_floor(main.distance + 2.5) == false \
			and main.track.has_floor(main.distance - 1.0):
		if runner.grounded:
			runner.request_jump()
		return

	var best: Dictionary = {}
	var bd := 9999.0
	for o in main.track.obstacles:
		var dd: float = float(o["d"]) - main.distance
		if dd > 0.0 and dd < bd:
			bd = dd
			best = o
	if best.is_empty() or bd > 20.0:
		main.touch_steer = 0.0
		return

	var g := Wave.ground_at(float(best["d"]))
	var h_top: float = float(best["y_max"]) - g
	var h_bot: float = float(best["y_min"]) - g
	var type := str(best["type"])

	match type:
		"gate", "tube":
			if bd < 7.0 and not runner.sliding:
				runner.request_slide()
		"drone":
			# Piège à saut : rester collé au sol, ne rien faire.
			main.touch_steer = 0.0
		"pillar":
			# Trop haut pour sauter : se décaler en profondeur.
			var ox: float = float(best["x"])
			main.touch_active = true
			main.touch_steer = (-1.0 if ox >= 0.0 else 1.0)
		_:
			# Sautable : déclencher quand l'obstacle est à portée de saut.
			if h_top <= 1.65 and runner.grounded and bd < main.speed * 0.42 + 2.0:
				runner.request_jump()


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok  %s" % label)
	else:
		printerr("  FAIL %s" % label)
		quit(1)
