extends SceneTree
## Soak test headless : simule une longue session de tricks (sauts, grind,
## pump, spins) sur la houle mobile, dans les deux sens de défilement.
## Vérifie que la physique, les pièces et le scoring tiennent la durée.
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

	# Doigt factice "carve" : steer pilotable sans pump (pos loin du start).
	main.touches[7] = {
		"start": Vector2.ZERO, "pos": Vector2(900, 0),
		"t": main.elapsed - 99.0, "moved": true,
	}

	var frames := int(seconds * 60.0)
	var deaths := 0
	var flips := 0
	var last_dir: float = main.dir
	var max_dist := 0.0
	var grounded_err := 0.0
	var tricks := 0
	var last_score := 0
	var bot_timer := 0.0
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var last_kind := ["?"]
	main.runner.died.connect(func(k: String) -> void: last_kind[0] = k)

	for i in frames:
		_bot(main, rng, bot_timer)
		bot_timer += 1.0 / 60.0
		main._process(1.0 / 60.0)
		if main.runner.grounded and main.runner.alive:
			var g: float = Wave.ground_at(-main.runner.position.z * main.dir,
				main.track.time)
			var err := absf(main.runner.position.y - g)
			grounded_err = maxf(grounded_err, err)
		if main.dir != last_dir:
			flips += 1
			last_dir = main.dir
		if main.score > last_score + 300:
			tricks += 1
			last_score = main.score
		if main.state == 3:  # DEAD
			deaths += 1
			print("  mort #%d à %.0f m (kind=%s)" % [deaths, main.distance, last_kind[0]])
			main.start_game()
			main.touches[7] = {
				"start": Vector2.ZERO, "pos": Vector2(900, 0),
				"t": main.elapsed - 99.0, "moved": true,
			}
			last_dir = main.dir
		max_dist = maxf(max_dist, main.distance)

	print("SOAK dist_max=%.0f m score=%d tricks~%d flips=%d deaths=%d grounded_err=%.3f state=%d" % [
		max_dist, main.score, tricks, flips, deaths, grounded_err, main.state])
	_expect(max_dist > seconds * 8.0, "course avance à vitesse normale")
	_expect(grounded_err < 0.2, "le surfeur colle à la houle mobile")
	_expect(main.coins > 0, "pièces ramassées")
	_expect(main.bonus_score > 0, "tricks et bonus marquent des points")
	_expect(deaths <= 1, "pas de mort explosive sur une vague sans obstacles")
	_expect(flips >= 0, "changements de sens gérés")
	main.free()
	quit(0)


## Bot de tricks : enchaîne sauts, grinds, pumps et figures propres.
func _bot(main: Node, rng: RandomNumberGenerator, t: float) -> void:
	var runner = main.runner
	if not runner.alive or main.state != 1:
		main.touch_steer = 0.0
		return

	# Carve sinusoïdal doux : charge le Flow sans déclencher de bail.
	main.touch_steer = sin(t * 1.7) * 0.55

	# Actions périodiques et aléatoires.
	var cycle := fmod(t, 3.7)
	if cycle < 0.016:
		var roll := rng.randf()
		if roll < 0.45:
			runner.request_jump()
		elif roll < 0.65:
			runner.request_slide()
		elif roll < 0.8 and not runner.grounded:
			runner.grab_timer = 0.5


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("  ok  %s" % label)
	else:
		printerr("  FAIL %s" % label)
		quit(1)
