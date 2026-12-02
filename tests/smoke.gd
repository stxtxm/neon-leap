extends SceneTree
## Smoke test headless : charge la scène principale, vérifie les systèmes
## critiques (course, saut, piste, HUD, sauvegarde) puis quitte avec un code
## d'erreur explicite. Lancé par test.sh via `godot --headless --script`.

const MAIN_SCENE := preload("res://scenes/Main.tscn")
const Palette = preload("res://scripts/palette.gd")
const SaveData = preload("res://scripts/save_data.gd")
const Updater = preload("res://scripts/updater.gd")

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
	_test_updater()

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
	_expect(main.updater != null, "updater instancié")
	_expect(main.audio != null, "audio instancié")
	_expect(main.camera != null and main.camera.current, "caméra active")
	_expect(main.state == TITLE, "démarrage sur l'écran titre")
	_expect(main.best_score >= 0, "meilleur score chargé")

	main._enter_title()
	_expect(main.hud.title_root.visible, "écran titre visible")
	main.hud.show_update("9.9.9")
	_expect(main.hud.update_root.visible, "bandeau de mise à jour affiché")
	_expect("9.9.9" in main.hud.update_button.text, "version affichée sur le bouton")
	main.hud.set_update_progress(0.5)
	_expect(absf(main.hud.update_bar.value - 50.0) < 0.1, "progression de mise à jour affichée")
	main.hud.hide_update()
	_expect(not main.hud.update_root.visible, "bandeau de mise à jour masqué")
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
	_expect(is_zero_approx(runner.x) and is_zero_approx(runner.carve), "coureur centré")

	runner.set_steer(1.0)
	runner.tick(0.2, true, 13.0)
	_expect(runner.x > 0.0, "carve à droite")
	_expect(runner.carve > 0.2, "planche inclinée en carve")

	runner.set_steer(-1.0)
	runner.tick(0.4, true, 13.0)
	_expect(runner.x < 1.0, "carve inverse ramène le surfeur")

	runner.set_steer(1.0)
	for i in 40:
		runner.tick(0.1, true, 13.0)
	_expect(absf(runner.x - runner.CARVE_LIMIT) < 0.01, "limite de la vague respectée")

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

	var tube_exit := [false]
	runner.trick_scored.connect(func(label: String, _points: int) -> void: tube_exit[0] = true)
	runner.request_slide()
	runner.tick(0.05, true, 13.0)
	runner.request_jump()
	for i in 40:
		runner.tick(0.02, true, 13.0)
		if runner.grounded:
			break
	_expect(tube_exit[0], "trick tube à la sortie de glisse")

	var box: Dictionary = runner.hitbox()
	_expect(box.has("half_w") and box.has("top"), "hitbox complète")

	var caught := [""]
	runner.trick_scored.connect(func(label: String, _points: int) -> void: caught[0] = label)
	runner.reset()
	runner.grounded = false
	runner.air_spin = TAU
	runner.y = 0.05
	runner.vy = -1.0
	runner.tick(0.05, true, 13.0)
	_expect(str(caught[0]) == "360", "trick 360 validé à l'atterrissage")

	runner.reset()
	runner.grounded = false
	runner.air_spin = PI * 1.5
	runner.y = 0.05
	runner.vy = -1.0
	runner.tick(0.05, true, 13.0)
	_expect(not runner.alive, "atterrissage hors axe = wipeout")
	runner.free()


func _test_track() -> void:
	print("[piste]")
	var track = preload("res://scripts/track.gd").new()
	root.add_child(track)
	await process_frame
	track.reset(1234)

	_expect(track.has_floor(0.0), "sol au départ")
	_expect(track.has_floor(9999.0), "sol continu (plus de trous)")
	_expect(track.floor_ranges.size() > 0, "tronçons de sol générés")
	_expect(track.next_module > 0, "modules préchauffés")

	track.debug_force_gap(10.0, 20.0)
	_expect(not track.has_floor(15.0), "trou de debug détecté")
	_expect(track.has_floor(25.0), "sol après le trou")
	track.debug_clear_debug_gaps()

	track.debug_spawn_coin(0.0, 1.0, 30.0)
	_expect(track.coins.size() > 0, "pièce générée")
	var coin_z: float = (track.coins[track.coins.size() - 1]["node"] as Node3D).position.z
	_expect(coin_z < 0.0, "pièce devant dans le sens +1")

	# Sens inverse : les modules et pièces doivent apparaître en +z.
	track.reset(1234, -1.0, 60.0)
	_expect(track.dir == -1.0, "direction inverse appliquée")
	track.ensure_ahead(60.0)
	var found_pos := false
	for coin in track.coins:
		if float(coin["d"]) > 60.0:
			found_pos = (coin["node"] as Node3D).position.z > 0.0
			break
	_expect(found_pos, "pièces spawnent en +z quand dir=-1")
	track.free()


func _test_run_loop() -> void:
	print("[boucle]")
	var main := MAIN_SCENE.instantiate()
	root.add_child(main)
	await process_frame
	main.start_game()
	# Doigt factice qui glisse : steer positif sans déclencher le pump.
	main.touches[7] = {
		"start": Vector2.ZERO, "pos": Vector2(400, 0),
		"t": main.elapsed - 10.0, "moved": true,
	}
	main.touch_steer = 1.0
	for i in 150:
		main._process(1.0 / 60.0)

	_expect(main.runner.x > 0.5, "carve déplace le surfeur")
	_expect(main.rush_charge > 0.0, "le carve charge le flow")
	_expect(main.distance > 20.0, "distance parcourue (%.1f m)" % main.distance)
	_expect(main.score > 0, "score calculé")
	_expect(main.speed > main.BASE_SPEED, "vitesse en hausse")
	_expect(main.track.floor_ranges.size() > 0, "piste suit la course")
	_expect(main.hud.score_value.text != "", "score affiché dans le HUD")

	main.rush_charge = 100.0
	main._process(1.0 / 60.0)
	_expect(main.rush_time > 0.0, "flow au max déclenche le boost")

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


func _test_updater() -> void:
	print("[mises à jour]")
	_expect(Updater.normalize_version("v1.2.3") == "1.2.3", "tag de release normalisé")
	_expect(Updater.is_newer("0.2.0", "0.1.0"), "version plus récente détectée")
	_expect(Updater.is_newer("0.10.0", "0.9.9"), "comparaison numérique des versions")
	_expect(not Updater.is_newer("0.1.0", "0.1.0"), "version identique ignorée")
	_expect(not Updater.is_newer("0.0.9", "0.1.0"), "version plus ancienne ignorée")

	var assets := [
		{"name": "checksums.txt", "state": "uploaded", "browser_download_url": "x"},
		{"name": "NeonLeap-v0.2.0.apk", "state": "uploaded", "browser_download_url": "y", "digest": "sha256:abc"},
	]
	var asset: Dictionary = Updater.pick_apk_asset(assets)
	_expect(str(asset.get("browser_download_url", "")) == "y", "APK choisi parmi les assets")
	_expect(Updater.pick_apk_asset([{"name": "notes.txt"}]).is_empty(), "absence d'APK gérée")
