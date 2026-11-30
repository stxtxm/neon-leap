extends SceneTree
## Smoke test headless : charge la scène principale, vérifie les systèmes
## critiques (course, saut, piste, HUD, sauvegarde) puis quitte avec un code
## d'erreur explicite. Lancé par test.sh via `godot --headless --script`.

const MAIN_SCENE := preload("res://scenes/Main.tscn")
const Palette = preload("res://scripts/palette.gd")
const SaveData = preload("res://scripts/save_data.gd")

# Miroir de l'enum State de main.gd (TITLE, PLAYING, PAUSED, DEAD).
const TITLE := 0
const PLAYING := 1
const PAUSED := 2

var checks := 0
var failures := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await _test_boot()
	await _test_runner()
	await _test_track()
	await _test_run_loop()
	_test_save_data()

	if failures == 0:
		print("SMOKE OK — %d vérifications" % checks)
		quit(0)
	else:
		printerr("SMOKE FAIL — %d échec(s) sur %d vérifications" % [failures, checks])
		quit(1)


func _expect(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("  ok  %s" % label)
	else:
		failures += 1
		printerr("  FAIL %s" % label)


func _test_boot() -> void:
	print("[boot]")
	var main := MAIN_SCENE.instantiate()
	root.add_child(main)
	await process_frame
	_expect(main.world != null, "monde instancié")
	_expect(main.track != null, "piste instanciée")
	_expect(main.runner != null, "coureur instancié")
	_expect(main.hud != null, "HUD instancié")
	_expect(main.audio != null, "audio instancié")
	_expect(main.camera != null and main.camera.current, "caméra active")
	_expect(main.state == TITLE, "démarrage sur l'écran titre")
	_expect(main.best_score >= 0, "meilleur score chargé")

	main._enter_title()
	_expect(main.hud.title_root.visible, "écran titre visible")
	main.start_game()
	_expect(main.state == PLAYING, "partie lancée")
	_expect(main.hud.hud_root.visible, "HUD de course visible")
	main._pause_game()
	_expect(main.state == PAUSED, "pause enclenchée")
	main._resume_game()
	_expect(main.state == PLAYING, "reprise après pause")

	main.free()
	await process_frame


func _test_runner() -> void:
	print("[runner]")
	var runner = preload("res://scripts/runner.gd").new()
	root.add_child(runner)
	await process_frame
	runner.reset()

	_expect(runner.alive, "coureur vivant au départ")
	_expect(runner.lane == 1 and is_zero_approx(runner.x), "coureur centré")

	_expect(runner.request_lane(1), "changement de voie à droite")
	_expect(runner.lane == 2, "voie cible atteinte")
	_expect(not runner.request_lane(1), "pas de voie au-delà de la grille")
	runner.request_lane(-1)
	runner.request_lane(-1)
	_expect(runner.lane == 0, "retour sur la voie de gauche")

	_expect(runner.request_jump(), "saut déclenché")
	runner.tick(0.05, true, 13.0)
	_expect(runner.y > 0.0 and not runner.grounded, "coureur en l'air")
	_expect(runner.request_jump(), "double saut autorisé")
	_expect(runner.jumps_used == 2, "deux sauts consommés")
	_expect(not runner.request_jump(), "pas de triple saut")

	runner.reset()
	runner.tick(0.05, true, 13.0)
	_expect(runner.request_slide(), "glissade au sol")
	_expect(runner.sliding, "coureur en glissade")
	_expect(float(runner.hitbox()["top"]) < 1.28, "hitbox réduite en glissade")

	var box: Dictionary = runner.hitbox()
	_expect(box.has("half_w") and box.has("top"), "hitbox complète")
	runner.free()


func _test_track() -> void:
	print("[piste]")
	var track = preload("res://scripts/track.gd").new()
	root.add_child(track)
	await process_frame
	track.reset(1234)

	_expect(track.has_floor(0.0), "sol au départ")
	_expect(not track.has_floor(9999.0), "pas de sol à l'infini")
	_expect(track.floor_ranges.size() > 0, "tronçons de sol générés")
	_expect(track.next_module > 0, "modules préchauffés")

	track.debug_force_gap(10.0, 20.0)
	_expect(not track.has_floor(15.0), "trou détecté")
	_expect(track.has_floor(25.0), "sol après le trou")
	track.debug_clear_debug_gaps()

	track.debug_spawn_obstacle("block", 1, 50.0)
	var standing := runner_hitbox(0.0, false)
	_expect(not track.check_hit(standing, 50.0).is_empty(), "collision debout sur bloc")
	_expect(track.check_hit(standing, 60.0).is_empty(), "pas de collision hors zone")

	track.debug_spawn_obstacle("gate", 1, 70.0)
	var sliding := runner_hitbox(0.0, true)
	_expect(not track.check_hit(standing, 70.0).is_empty(), "portique bloquant debout")
	_expect(track.check_hit(sliding, 70.0).is_empty(), "portique franchissable en glissade")

	track.debug_spawn_coin(0.0, 1.0, 30.0)
	_expect(track.coins.size() > 0, "pièce générée")
	track.free()


func runner_hitbox(x: float, sliding: bool) -> Dictionary:
	return {
		"x": x,
		"y": 0.0,
		"z": 0.0,
		"half_w": 0.36,
		"top": 0.6 if sliding else 1.28,
	}


func _test_run_loop() -> void:
	print("[boucle]")
	var main := MAIN_SCENE.instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	for i in 150:
		main._process(1.0 / 60.0)

	_expect(main.distance > 20.0, "distance parcourue (%.1f m)" % main.distance)
	_expect(main.score > 0, "score calculé")
	_expect(main.speed > main.BASE_SPEED, "vitesse en hausse")
	_expect(main.track.floor_ranges.size() > 0, "piste suit la course")
	_expect(main.hud.score_value.text != "", "score affiché dans le HUD")

	main.free()
	await process_frame


func _test_save_data() -> void:
	print("[sauvegarde]")
	var path := "user://smoke_%d.cfg" % Time.get_ticks_usec()
	var payload := {
		"best_score": 4242,
		"best_distance": 128.5,
		"best_combo": 9,
		"runs": 3,
		"muted": true,
	}
	_expect(SaveData.write_data(payload, path), "écriture du fichier")
	var loaded: Dictionary = SaveData.load_data(path)
	_expect(int(loaded["best_score"]) == 4242, "score relu")
	_expect(is_equal_approx(float(loaded["best_distance"]), 128.5), "distance relue")
	_expect(int(loaded["best_combo"]) == 9, "combo relu")
	_expect(int(loaded["runs"]) == 3, "runs relus")
	_expect(bool(loaded["muted"]), "option son relue")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_expect(not FileAccess.file_exists(path), "fichier de test nettoyé")
	_expect(Palette.accent_for(0) == Palette.CYAN, "palette du secteur 1")
