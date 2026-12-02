extends Node3D
## Chef d'orchestre de Shorebreak Surfers : relie monde, piste, le surfeur,
## l'audio, le HUD et
## sauvegarde, puis gère les états de jeu et les entrées tactiles/clavier.

const World = preload("res://scripts/world.gd")
const Track = preload("res://scripts/track.gd")
const Runner = preload("res://scripts/runner.gd")
const Hud = preload("res://scripts/hud.gd")
const AudioManager = preload("res://scripts/audio_manager.gd")
const SaveData = preload("res://scripts/save_data.gd")
const Updater = preload("res://scripts/updater.gd")
const Palette = preload("res://scripts/palette.gd")
const Wave = preload("res://scripts/wave.gd")

enum State { TITLE, PLAYING, PAUSED, DEAD }

# Caméra orthographique de profil : vrai plan 2D (axes écran = y vertical,
# z horizontal). Le surfeur avance vers la droite (-z), la houle roule dessous
# et la lèvre déroule en rideau de fond. Plus de profondeur jouable : les
# obstacles font toute la largeur, seuls saut et glissé comptent.
const CAM_X := 12.0
const CAM_SIZE := 9.5

const BASE_SPEED := 14.0
const MAX_SPEED := 34.0
const SPEED_PER_METER := 0.02
## Rendement de la descente sur la face : pomper vers le creux relance le run.
const TRIM_GAIN := 0.08
const RUSH_SPEED := 1.36
const RUSH_DURATION := 6.0
const BOOST_SPEED := 1.22
const BOOST_DURATION := 5.0
const MAGNET_DURATION := 8.0
const SECTOR_LENGTH := 420.0
const MILESTONE_EVERY := 250.0
const START_HINT := "TAP = SAUT · GLISSÉ = GRIND · MAINTIENIR = PUMP · ↕↔ = FIGURES"
const FLOW_DECAY := 5.0
const FLOW_PUMP := 4.0
const TAP_MAX := 36.0
const HOLD_TIME := 0.45
const SWIPE_MIN := 56.0
const COIN_BASE := 25
const GRIND_POINTS := 40
const PUMP_POINTS := 60
const ROC_POINTS := 400
const AIR_POINTS := 140
const SLAM_POINTS := 160
const STEER_IMPULSE_TIME := 0.55
const STYLE_WINDOW := 4.0

var state := State.TITLE
var distance := 0.0
var speed := BASE_SPEED
var trim := 0.0
var score := 0
var bonus_score := 0
var coins := 0
var combo := 0
var best_combo := 0
var combo_timer := 0.0
var rush_charge := 0.0
var rush_time := 0.0
var sector := 0
var best_score := 0
var muted := false
var data: Dictionary = {}
var run_record := false
var over_shown := false
var over_delay := 0.0
var elapsed := 0.0
var shake := 0.0

var world: Node3D
var track: Node3D
var runner: Node3D
var hud: CanvasLayer
var updater: Node
var audio: Node
var camera_rig: Node3D
var camera: Camera3D

## Sens de défilement de la houle : +1 = vers -z (droite), -1 = vers +z.
## Retiré aléatoirement à chaque run puis potentiellement à chaque secteur.
var dir := 1.0
## Doigts actifs : index -> {start, pos, t, moved}. Multitouch complet.
var touches: Dictionary = {}
var touch_steer := 0.0
var pump_sign := 0.0
var _chord := false
var _chord_scored := false
var _pump_index := -1
var _pump_hold := 0.0
var _slide_held := false
var _slide_start_distance := 0.0
## Combo de style : les tricks enchaînés dans STYLE_WINDOW secondes
## rapportent de plus en plus (multiplicateur jusqu'à ×4).
var style_combo := 0
var style_timer := 0.0

var _rush_shown := -1.0
var _rush_active_shown := false
var boost_time := 0.0
var magnet_time := 0.0
var impulse_dir := 0.0
var impulse_time := 0.0
var _next_milestone := MILESTONE_EVERY


func _ready() -> void:
	world = World.new()
	world.name = "World"
	add_child(world)

	track = Track.new()
	track.name = "Track"
	add_child(track)

	runner = Runner.new()
	runner.name = "Runner"
	add_child(runner)

	_build_camera()

	audio = AudioManager.new()
	audio.name = "Audio"
	add_child(audio)

	hud = Hud.new()
	hud.name = "HUD"
	add_child(hud)
	_connect_hud()

	updater = Updater.new()
	updater.name = "Updater"
	add_child(updater)
	_connect_updater()

	runner.jumped.connect(_on_jumped)
	runner.landed.connect(_on_landed)
	runner.trick_scored.connect(_on_trick)
	runner.died.connect(_on_died)

	data = SaveData.load_data()
	best_score = int(data.get("best_score", 0))
	muted = bool(data.get("muted", false))
	audio.set_muted(muted)
	hud.set_muted(muted)

	_enter_title()
	updater.check_for_update()


func _connect_hud() -> void:
	hud.play_pressed.connect(start_game)
	hud.retry_pressed.connect(start_game)
	hud.menu_pressed.connect(_go_menu)
	hud.pause_pressed.connect(_pause_game)
	hud.resume_pressed.connect(_resume_game)
	hud.mute_pressed.connect(_toggle_mute)
	hud.update_pressed.connect(_on_update_pressed)


func _connect_updater() -> void:
	updater.update_available.connect(_on_update_available)
	updater.download_started.connect(_on_update_download_started)
	updater.download_progress.connect(_on_update_progress)
	updater.download_ready.connect(_on_update_download_ready)
	updater.install_permission_required.connect(_on_update_permission_required)
	updater.install_launched.connect(_on_update_install_launched)
	updater.install_cancelled.connect(_on_update_install_cancelled)
	updater.failed.connect(_on_update_failed)


func _build_camera() -> void:
	camera_rig = Node3D.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = CAM_SIZE
	camera.near = 0.1
	camera.far = 500.0
	camera_rig.add_child(camera)
	camera.current = true

	camera_rig.position = Vector3(CAM_X, runner.position.y + 1.0, runner.position.z)
	camera_rig.look_at(Vector3(-100.0, runner.position.y + 0.9, runner.position.z), Vector3.UP)


# ---------------------------------------------------------------- boucle


func _process(delta: float) -> void:
	elapsed += delta
	shake = maxf(0.0, shake - delta * 2.2)
	# Une seule horloge pour la houle : le runner interroge le sol au même
	# temps que le track (pièces, caméra) — pas de désynchronisation en pause.
	runner.anim_time = track.time

	match state:
		State.TITLE:
			runner.tick(delta, true, 0.0)
			world.update_focus(runner.position.z)
		State.PLAYING:
			_process_playing(delta)
		State.PAUSED:
			pass
		State.DEAD:
			runner.tick(delta, false, 0.0)
			world.update_focus(runner.position.z)
			if not over_shown:
				over_delay -= delta
				if over_delay <= 0.0:
					_show_game_over()

	_update_camera(delta)


func _process_playing(delta: float) -> void:
	var target_speed := minf(MAX_SPEED, BASE_SPEED + distance * SPEED_PER_METER)

	# Le trim de face n'a plus de sens en profil : la vitesse vient de la
	# distance, des bonus et du Flow. On garde la variable pour le HUD/save.
	trim = lerpf(trim, 0.0, minf(1.0, delta * 3.5))
	var trim_boost := 1.0

	var speed_mult := 1.0
	if rush_time > 0.0:
		rush_time = maxf(0.0, rush_time - delta)
		rush_charge = 100.0 * rush_time / RUSH_DURATION
		speed_mult = RUSH_SPEED
		if rush_time <= 0.0:
			_end_rush()
	else:
		if rush_charge >= 100.0:
			_start_rush()
			speed_mult = RUSH_SPEED
	if boost_time > 0.0:
		boost_time = maxf(0.0, boost_time - delta)
		speed_mult *= BOOST_SPEED
	if magnet_time > 0.0:
		magnet_time = maxf(0.0, magnet_time - delta)
	speed = target_speed * trim_boost * speed_mult

	if impulse_time > 0.0:
		impulse_time = maxf(0.0, impulse_time - delta)
	var steer := touch_steer if not touches.is_empty() else Input.get_axis("ui_left", "ui_right")
	if absf(steer) < 0.01 and impulse_time > 0.0:
		steer = impulse_dir
	runner.set_steer(steer)

	var step := speed * delta
	distance += step
	runner.position.z = -distance * dir
	runner.tick(delta, track.has_floor(distance), speed)

	# Le doigt immobile charge le pump : vitesse et Flow montent tant qu'il
	# reste posé (relâché = petit trick "PUMP").
	_update_pump(delta)

	var now_sliding: bool = runner.sliding
	if now_sliding and not _slide_held:
		_slide_held = true
		_slide_start_distance = distance
		rush_charge = minf(100.0, rush_charge + 8.0)
		shake = maxf(shake, 0.12)
		hud.announce("GRIND", Palette.GOLD)
		audio.play_sfx("slide", 0.95, -7.0)
	elif _slide_held and not now_sliding:
		_slide_held = false
		if runner.alive:
			var grind_distance := distance - _slide_start_distance
			if grind_distance > 0.5:
				var gain := GRIND_POINTS * mini(maxi(combo, 1), 12)
				_score_trick("GRIND", gain)
				shake = maxf(shake, 0.2)

	_update_flow(delta)
	track.ensure_ahead(distance)
	world.update_focus(runner.position.z)

	if combo_timer > 0.0:
		combo_timer = maxf(0.0, combo_timer - delta)
		if combo_timer <= 0.0 and combo > 0:
			combo = 0
			hud.set_combo(0)
	if style_timer > 0.0:
		style_timer = maxf(0.0, style_timer - delta)
		if style_timer <= 0.0:
			style_combo = 0
			hud.set_combo(0)

	_check_coins(step)
	_check_pickups()
	_check_milestone()

	if runner.y < -6.0:
		_die("fall")
		return

	_update_sector()
	score = int(distance * 10.0) + bonus_score
	hud.set_score(score)
	hud.set_distance(distance)
	hud.set_speed_fx(_speed_intensity())
	_update_rush_hud()


func _update_camera(delta: float) -> void:
	# Plan 2D : la caméra suit le SOL (pas le saut), sinon les bonds
	# disparaîtraient du cadre. axe écran horizontal = z, vertical = y.
	var focus_z: float = runner.position.z
	var ground_y := Wave.ground_at(-focus_z * dir, track.time)
	var speed_fx := _speed_intensity()
	var cam_pos := Vector3(CAM_X, ground_y + 1.05 + speed_fx * 0.25, focus_z)
	var look := Vector3(-100.0, ground_y + 0.55, focus_z)
	if state == State.TITLE:
		cam_pos = Vector3(CAM_X, ground_y + 1.5, focus_z + 0.4)
		look = Vector3(-100.0, ground_y + 1.1, focus_z + 0.4)
	elif state == State.PLAYING:
		cam_pos.y += sin(elapsed * 1.15) * 0.04

	camera_rig.position = camera_rig.position.lerp(cam_pos, minf(1.0, delta * 6.0))
	camera_rig.look_at(look, Vector3.UP)

	# Zoom doux avec la vitesse : on ouvre le cadre quand ça file.
	var target_size := CAM_SIZE + speed_fx * 1.8
	if rush_time > 0.0:
		target_size += 0.7
	camera.size = lerpf(camera.size, target_size, minf(1.0, delta * 2.5))

	var s := shake * shake
	camera.h_offset = sin(elapsed * 57.0) * s * 0.32
	camera.v_offset = cos(elapsed * 43.0) * s * 0.26


# ---------------------------------------------------------------- états


func _enter_title() -> void:
	state = State.TITLE
	over_shown = false
	_reset_run()
	hud.show_title(best_score)
	hud.set_best(best_score)
	audio.duck_music(false)


func start_game() -> void:
	if state == State.PLAYING:
		return
	audio.play_sfx("ui", 1.0, -7.0)
	_reset_run()
	state = State.PLAYING
	hud.show_hud()
	hud.set_hint(START_HINT, 4.5)
	hud.set_best(best_score)
	hud.announce("EN MER", Palette.CYAN)
	hud.flash(Palette.ORANGE, 0.14, 0.4)
	audio.duck_music(false)


func _reset_run() -> void:
	distance = 0.0
	speed = BASE_SPEED
	score = 0
	bonus_score = 0
	coins = 0
	combo = 0
	best_combo = 0
	combo_timer = 0.0
	rush_charge = 0.0
	rush_time = 0.0
	trim = 0.0
	sector = 0
	boost_time = 0.0
	magnet_time = 0.0
	impulse_dir = 0.0
	impulse_time = 0.0
	_next_milestone = MILESTONE_EVERY
	over_shown = false
	over_delay = 0.0
	shake = 0.0
	touch_steer = 0.0
	pump_sign = 0.0
	_slide_held = false
	_chord = false
	_chord_scored = false
	_pump_index = -1
	_pump_hold = 0.0
	_rush_shown = 0.0
	_rush_active_shown = false

	# Le run part toujours sur une houle dans un sens tiré au sort.
	dir = 1.0 if randi() % 2 == 0 else -1.0
	touches.clear()
	_chord = false
	_chord_scored = false
	_pump_index = -1
	_pump_hold = 0.0
	style_combo = 0
	style_timer = 0.0

	track.reset(-1, dir, 0.0)
	runner.reset()
	runner.direction = dir
	runner.position.z = 0.0
	world.set_dir(dir)
	_apply_accent(0)
	world.update_focus(0.0)

	hud.set_score(0)
	hud.set_distance(0.0)
	hud.set_coins(0)
	hud.set_combo(0)
	hud.set_rush(0.0, false)
	hud.set_speed_fx(0.0)


func 	_pause_game() -> void:
	if state != State.PLAYING:
		return
	state = State.PAUSED
	runner.set_steer(0.0)
	touch_steer = 0.0
	touches.clear()
	_pump_index = -1
	runner.pumping = false
	hud.show_pause()
	hud.set_speed_fx(0.0)
	audio.duck_music(true)
	audio.play_sfx("ui", 0.9, -8.0)


func _resume_game() -> void:
	if state != State.PAUSED:
		return
	state = State.PLAYING
	hud.hide_pause()
	audio.duck_music(false)
	audio.play_sfx("ui", 1.05, -8.0)


func _go_menu() -> void:
	audio.play_sfx("ui", 0.9, -8.0)
	audio.duck_music(false)
	_enter_title()


func _die(kind: String) -> void:
	if state != State.PLAYING:
		return
	speed = 0.0
	runner.die(kind)


func _on_died(_kind: String) -> void:
	state = State.DEAD
	score = int(distance * 10.0) + bonus_score
	over_delay = 0.7
	over_shown = false
	shake = 1.0
	_end_rush()
	hud.set_speed_fx(0.0)
	hud.flash(Palette.ORANGE, 0.55, 0.75)
	audio.duck_music(true)
	audio.play_sfx("hit", 1.0, -2.0)

	run_record = SaveData.record(data, score, distance, best_combo)
	best_score = int(data.get("best_score", best_score))


func _show_game_over() -> void:
	over_shown = true
	hud.show_game_over({
		"score": score,
		"best": best_score,
		"distance": distance,
		"coins": coins,
		"combo": best_combo,
	}, run_record)
	if run_record:
		audio.play_sfx("record", 1.0, -3.0)


func _toggle_mute() -> void:
	muted = not muted
	if not muted:
		audio.play_sfx("ui", 1.0, -8.0)
	audio.set_muted(muted)
	hud.set_muted(muted)
	data["muted"] = muted
	SaveData.write_data(data)


# ---------------------------------------------------------------- mises à jour


func _on_update_pressed() -> void:
	audio.play_sfx("ui", 1.0, -7.0)
	updater.begin_update()


func _on_update_available(version: String) -> void:
	hud.show_update(version)


func _on_update_download_started() -> void:
	hud.set_update_downloading()


func _on_update_progress(ratio: float) -> void:
	hud.set_update_progress(ratio)


func _on_update_download_ready() -> void:
	hud.set_update_ready("PRÊT · OUVERTURE DE L'INSTALLATEUR")


func _on_update_permission_required() -> void:
	hud.set_update_ready("AUTORISEZ LES INSTALLATIONS, PUIS RÉESSAYEZ", Palette.GOLD)


func _on_update_install_launched() -> void:
	hud.set_update_installing()


func _on_update_install_cancelled() -> void:
	hud.set_update_ready("INSTALLATION ANNULÉE", Palette.MUTED)


func _on_update_failed(message: String) -> void:
	hud.set_update_ready(message, Palette.MAGENTA)


# ---------------------------------------------------------------- course


func _check_coins(step: float) -> void:
	var magnet := magnet_time > 0.0
	var reach := maxf(0.9, step + 0.4) * (1.7 if magnet else 1.0)
	# Hauteurs absolues sur la houle mobile : même temps que le track.
	var t: float = track.time
	var ground := Wave.ground_at(distance, t)
	var runner_bottom: float = ground + float(runner.y)
	var runner_top: float = runner_bottom + (0.6 if runner.sliding else 1.28)

	for coin in track.coins:
		if bool(coin["taken"]):
			continue
		var d := float(coin["d"])
		if absf(d - distance) > reach:
			continue
		var coin_y := Wave.ground_at(d, t) + float(coin["rel_y"])
		if coin_y < runner_bottom - 0.25 or coin_y > runner_top + 0.35:
			continue

		coin["taken"] = true
		var node: Node3D = coin["node"]
		if is_instance_valid(node):
			node.visible = false

		coins += 1
		combo += 1
		best_combo = maxi(best_combo, combo)
		combo_timer = 3.2
		var gain := COIN_BASE * mini(combo, 12)
		if rush_time > 0.0:
			gain = int(gain * 1.5)
		bonus_score += gain
		if rush_time <= 0.0:
			rush_charge = minf(100.0, rush_charge + 5.0)

		hud.set_coins(coins)
		hud.set_combo(combo)
		audio.play_sfx("coin", 1.0 + minf(float(combo), 14.0) * 0.022, -6.0)
		if combo > 1 and combo % 10 == 0:
			hud.announce("COMBO ×%d" % combo, Palette.GOLD)


func _check_pickups() -> void:
	var hit: Dictionary = track.check_pickup(runner.hitbox(), distance)
	if hit.is_empty():
		return
	hit["taken"] = true
	var node: Node3D = hit["node"]
	if is_instance_valid(node):
		node.visible = false
	match str(hit["type"]):
		"boost":
			boost_time = BOOST_DURATION
			rush_charge = minf(100.0, rush_charge + 15.0)
			hud.announce("BOOST !", Palette.GOLD)
			hud.flash(Palette.GOLD, 0.2, 0.5)
			audio.play_sfx("rush", 1.1, -4.0)
			shake = maxf(shake, 0.3)
		"magnet":
			magnet_time = MAGNET_DURATION
			hud.announce("AIMANT !", Palette.MAGENTA)
			audio.play_sfx("coin", 0.9, -6.0)
		"shield":
			# Plus d'obstacles : le bouclier devient un bonus de style.
			_score_trick("SHIELD", 350)
			if rush_time <= 0.0:
				rush_charge = minf(100.0, rush_charge + 10.0)
		"revive":
			_score_trick("STAR", 800)
			if rush_time <= 0.0:
				rush_charge = minf(100.0, rush_charge + 20.0)
		_:
			_score_trick("ÉTOILE", 300)
			if rush_time <= 0.0:
				rush_charge = minf(100.0, rush_charge + 8.0)


func _check_milestone() -> void:
	if distance < _next_milestone:
		return
	_next_milestone += MILESTONE_EVERY
	var meters := int(_next_milestone)
	hud.announce("%d m !" % meters, Palette.CYAN)
	hud.flash(Palette.CYAN, 0.08, 0.4)
	audio.play_sfx("ui", 1.15, -8.0)


func _update_sector() -> void:
	var next_sector := int(distance / SECTOR_LENGTH)
	if next_sector == sector:
		return
	sector = next_sector
	# La houle peut changer de sens à chaque secteur : le monde est
	# reconstruit autour du surfeur dans la nouvelle direction.
	if randi() % 2 == 0:
		_flip_dir()
	else:
		_apply_accent(sector)
	var color := Palette.accent_for(sector)
	var side := "DROITE" if dir > 0.0 else "GAUCHE"
	hud.announce("HOULE %02d · %s" % [sector + 1, side], color)
	hud.flash(color, 0.16, 0.5)


func _flip_dir() -> void:
	dir = -dir
	# Reconstruction complète de la piste dans le nouveau sens, ancrée sur
	# la distance courante : les modules à venir spawnent devant.
	track.reset(-1, dir, distance)
	runner.direction = dir
	# Repositionner tout de suite : sinon le z garde l'ancien signe une
	# frame et la houle sauterait visuellement au changement de sens.
	runner.position.z = -distance * dir
	world.set_dir(dir)
	_apply_accent(sector)


func _apply_accent(index: int) -> void:
	var color := Palette.accent_for(index)
	track.set_sector(index)
	world.set_accent(color)
	runner.set_accent(color)
	hud.set_accent(color)


func _start_rush() -> void:
	rush_time = RUSH_DURATION
	rush_charge = 100.0
	runner.set_rush(true)
	hud.set_rush(100.0, true)
	hud.announce("FLOW MAX", Palette.GOLD)
	hud.flash(Palette.GOLD, 0.22, 0.5)
	audio.play_sfx("rush", 1.0, -3.0)
	shake = maxf(shake, 0.35)
	_rush_shown = 100.0
	_rush_active_shown = true


func _end_rush() -> void:
	rush_time = 0.0
	rush_charge = 0.0
	runner.set_rush(false)
	hud.set_rush(0.0, false)
	_rush_shown = 0.0
	_rush_active_shown = false


func _update_flow(delta: float) -> void:
	if rush_time > 0.0 or not runner.alive:
		return
	var amount := absf(runner.carve)
	if runner.grounded and (runner.sliding or amount > 0.2 or runner.pumping) and distance > 4.0:
		var gain := 3.0 + maxf(amount, 0.7) * 9.0
		if runner.pumping:
			gain += 6.0
		rush_charge = minf(100.0, rush_charge + delta * gain)
		var direction := signf(runner.carve)
		if pump_sign != 0.0 and direction != pump_sign and amount > 0.45:
			rush_charge = minf(100.0, rush_charge + FLOW_PUMP)
			shake = maxf(shake, 0.08)
		if amount > 0.35:
			pump_sign = direction
	else:
		rush_charge = maxf(0.0, rush_charge - delta * FLOW_DECAY)
		pump_sign = 0.0


## Doigt posé sans bouger : pump. Le relâchement après HOLD_TIME rapporte
## un trick PUMP ; tant que le doigt reste, la vitesse et le Flow montent.
func _update_pump(delta: float) -> void:
	var found := -1
	for index in touches:
		var t: Dictionary = touches[index]
		var held := elapsed - float(t["t"])
		var moved := (t["pos"] as Vector2).distance_to(t["start"])
		if held > HOLD_TIME and moved < 30.0 and state == State.PLAYING:
			found = index
			break
	_pump_index = found
	runner.pumping = found >= 0 and runner.grounded
	if found >= 0:
		_pump_hold += delta
		# La pompe recharge la vitesse par palier et gonfle le Flow.
		if _pump_hold > 0.4:
			speed = minf(MAX_SPEED * 1.15, speed + delta * 2.4)
			rush_charge = minf(100.0, rush_charge + delta * 9.0)
	else:
		if _pump_hold > 0.8 and runner.alive:
			_score_trick("PUMP", PUMP_POINTS)
		_pump_hold = 0.0


## Score un trick : les enchaînements dans STYLE_WINDOW s multiplient.
func _score_trick(label: String, base_points: int) -> void:
	if not runner.alive:
		return
	style_combo = mini(style_combo + 1, 8)
	style_timer = STYLE_WINDOW
	var mult := 1.0 + float(style_combo - 1) * 0.25
	var points := int(base_points * mult)
	bonus_score += points
	if rush_time <= 0.0:
		rush_charge = minf(100.0, rush_charge + 16.0)
	var suffix := ""
	if style_combo > 1:
		suffix = " ×%d" % style_combo
		hud.announce("%s%s  +%d" % [label, suffix, points], Palette.GOLD)
	if label != "GRIND":
		audio.play_sfx("rush", 1.08, -7.0)
	shake = maxf(shake, 0.22)


func _on_trick(label: String, points: int) -> void:
	_score_trick(label, points)


func _update_rush_hud() -> void:
	var display := 100.0 if rush_time > 0.0 else rush_charge
	var active := rush_time > 0.0
	if active == _rush_active_shown and absf(display - _rush_shown) < 0.5:
		return
	hud.set_rush(display, active)
	_rush_shown = display
	_rush_active_shown = active


func _speed_intensity() -> float:
	var max_rush_speed := MAX_SPEED * RUSH_SPEED
	return clampf((speed - BASE_SPEED) / (max_rush_speed - BASE_SPEED), 0.0, 1.0)


func _on_jumped(kind: int) -> void:
	if kind == 2:
		audio.play_sfx("double_jump", 1.0, -5.0)
	else:
		audio.play_sfx("jump", 1.0, -5.0)


func _on_landed(force: float, dive: bool) -> void:
	audio.play_sfx("land", 0.92 + force * 0.1, -10.0 + force * 4.0)
	shake = maxf(shake, force * (0.4 if dive else 0.26))


# ---------------------------------------------------------------- entrées


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_begin_pointer(touch.index, touch.position)
		else:
			_end_pointer(touch.index, touch.position)
	elif event is InputEventScreenDrag:
		var drag_event := event as InputEventScreenDrag
		_update_touch(drag_event.index, drag_event.position)
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			if mouse.pressed:
				_begin_pointer(-1, mouse.position)
			else:
				_end_pointer(-1, mouse.position)
	elif event is InputEventMouseMotion:
		_update_touch(-1, (event as InputEventMouseMotion).position)
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			_handle_key(key)


# ------------------------------------------------------------ gestes (multitouch)
##
## Chaque doigt est suivi dans `touches`. Au relâchement on classe le geste :
##   tap court            -> SAUT
##   swipe bas            -> GRIND (glissé) au sol, dive en l'air
##   swipe haut           -> AIR (grab) en l'air, grand saut au sol
##   swipe gauche/droite  -> steer / figure (air spin géré par le runner)
##   maintien > HOLD_TIME -> PUMP (vitesse + Flow, relâché = trick)
##   deux doigts ensemble -> ROC (gross bonus, une fois par accord)

func _begin_pointer(index: int, at: Vector2) -> void:
	if state != State.PLAYING or touches.has(index):
		return
	touches[index] = {
		"start": at,
		"pos": at,
		"t": elapsed,
		"moved": false,
	}
	# Accord : un deuxième doigt posé pendant qu'un autre est actif.
	if touches.size() >= 2:
		_chord = true
		_chord_scored = false


func _update_touch(index: int, at: Vector2) -> void:
	if not touches.has(index):
		return
	var t: Dictionary = touches[index]
	t["pos"] = at
	if (at as Vector2).distance_to(t["start"]) > 22.0:
		t["moved"] = true
	# Le steer du carve suit le doigt le plus récent qui glisse.
	var offset := at.x - (t["start"] as Vector2).x
	touch_steer = clampf(offset / 85.0, -1.0, 1.0)


func _end_pointer(index: int, at: Vector2) -> void:
	if not touches.has(index):
		return
	var t: Dictionary = touches[index]
	touches.erase(index)
	if touches.is_empty():
		touch_steer = 0.0
		_chord = false
	if state != State.PLAYING or not runner.alive:
		return

	var held := elapsed - float(t["t"])
	var moved := bool(t["moved"])
	var drag: Vector2 = at - (t["start"] as Vector2)

	# ROC : deux doigts qui se touchent ensemble — petite fenêtre de timing.
	if _chord and not _chord_scored and held < 0.7 and drag.length() < TAP_MAX * 1.4:
		_chord_scored = true
		_score_trick("ROC", ROC_POINTS)
		hud.flash(Palette.MAGENTA, 0.2, 0.6)
		return

	# Tap : geste le plus court et le moins ample gagne.
	if held < 0.32 and drag.length() < TAP_MAX:
		# Tap pendant qu'un autre doigt pompe = petit ollie de pump.
		runner.request_jump()
		return

	# Glissé : la direction dominante décide du trick.
	if drag.length() >= SWIPE_MIN:
		if absf(drag.y) >= absf(drag.x):
			if drag.y > 0.0:
				# GRIND : plaqué au sol, recharge le Flow, points à la sortie.
				if runner.request_slide():
					audio.play_sfx("slide", 0.95, -7.0)
			else:
				# AIR : grab en l'air, grand ollie au sol.
				if runner.grounded:
					runner.request_jump()
				else:
					runner.grab_timer = 0.55
					_score_trick("AIR", AIR_POINTS)
		else:
			# Latéral : carve/figure — l'air spin est déjà géré par le
			# steer du runner, on ajoute juste l'impulsion pour le sol.
			impulse_dir = signf(drag.x)
			impulse_time = STEER_IMPULSE_TIME
			if not runner.grounded:
				runner.set_steer(signf(drag.x))
		return

	# Doigt posé longtemps sans bouger : fin de pump (le scoring est dans
	# _update_pump quand plus aucun doigt ne pompe).
	if held >= HOLD_TIME:
		return


func _handle_key(event: InputEventKey) -> void:
	var key := event.keycode
	if key == KEY_ESCAPE or key == KEY_P or event.is_action_pressed("ui_cancel"):
		if state == State.PLAYING:
			_pause_game()
		elif state == State.PAUSED:
			_resume_game()
		return

	if event.is_action_pressed("ui_accept"):
		match state:
			State.TITLE:
				start_game()
			State.PLAYING:
				runner.request_jump()
			State.PAUSED:
				_resume_game()
			State.DEAD:
				if over_shown:
					start_game()
		return

	if state != State.PLAYING:
		return

	if event.is_action_pressed("ui_up"):
		runner.request_jump()
	elif event.is_action_pressed("ui_down"):
		if runner.request_slide():
			audio.play_sfx("slide", 0.95, -7.0)
