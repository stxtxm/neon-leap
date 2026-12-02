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

# Caméra de profil type Jetpack Joyride : sur le côté +x de la vague, le
# surfeur avance vers la droite de l'écran (direction -z), la houle roule
# dessous et la lèvre déroule en arrière-plan. runner.x = profondeur (axe x),
# utilisée pour les lignes de pièces et les esquives latérales d'obstacles.
const CAM_X := 15.5
const CAM_BACK := 4.0
const CAM_UP := 3.1
const LOOK_AHEAD := 8.0
const BASE_FOV := 58.0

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
const START_HINT := "TAP = SAUT · GLISSE = DODGE"
const FLOW_DECAY := 5.0
const FLOW_PUMP := 4.0
const TAP_MAX := 36.0
const COIN_BASE := 25
const NEAR_MISS_SCORE := 20
const SLIDE_RIDE_POINTS := 25
const RIDE_FLOW_BOOST := 8.0
const STAR_POINTS := 300
const STEER_IMPULSE_TIME := 0.55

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

var touch_start := Vector2.ZERO
var touch_active := false
var touch_index := -1
var touch_steer := 0.0
var pump_sign := 0.0
var _slide_held := false
var _slide_start_distance := 0.0

var _rush_shown := -1.0
var _rush_active_shown := false
var boost_time := 0.0
var magnet_time := 0.0
var shield_charges := 0
var revive_available := false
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
	camera.fov = BASE_FOV
	camera.near = 0.08
	camera.far = 420.0
	camera_rig.add_child(camera)
	camera.current = true

	camera_rig.position = Vector3(
		CAM_X,
		runner.position.y + CAM_UP,
		runner.position.z + CAM_BACK)
	camera_rig.look_at(
		Vector3(
			runner.position.x * 0.3,
			runner.position.y + 0.7,
			runner.position.z - LOOK_AHEAD),
		Vector3.UP)


# ---------------------------------------------------------------- boucle


func _process(delta: float) -> void:
	elapsed += delta
	shake = maxf(0.0, shake - delta * 2.2)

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
	var steer := touch_steer if touch_active else Input.get_axis("ui_left", "ui_right")
	if absf(steer) < 0.01 and impulse_time > 0.0:
		steer = impulse_dir
	runner.set_steer(steer)

	var step := speed * delta
	distance += step
	runner.position.z = -distance
	runner.tick(delta, track.has_floor(distance), speed)

	var now_sliding: bool = runner.sliding
	if now_sliding and not _slide_held:
		_slide_held = true
		_slide_start_distance = distance
		rush_charge = minf(100.0, rush_charge + RIDE_FLOW_BOOST)
		shake = maxf(shake, 0.12)
		hud.announce("RIDE", Palette.GOLD)
		audio.play_sfx("slide", 0.95, -7.0)
	elif _slide_held and not now_sliding:
		_slide_held = false
		if runner.alive:
			var ride_distance := distance - _slide_start_distance
			if ride_distance > 0.5:
				var gain := SLIDE_RIDE_POINTS * mini(maxi(combo, 1), 12)
				bonus_score += gain
				score = int(distance * 10.0) + bonus_score
				hud.set_score(score)
				hud.announce("RIDE +%d" % gain, Palette.GOLD)
				audio.play_sfx("rush", 1.0, -7.0)
				shake = maxf(shake, 0.2)

	_update_flow(delta)
	track.ensure_ahead(distance)
	world.update_focus(runner.position.z)

	if combo_timer > 0.0:
		combo_timer = maxf(0.0, combo_timer - delta)
		if combo_timer <= 0.0 and combo > 0:
			combo = 0
			hud.set_combo(0)

	_check_coins(step)
	_check_pickups()
	if _check_collision():
		return
	_check_near_miss()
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
	var focus: Vector3 = runner.position
	var speed_fx := _speed_intensity()
	var cam_pos := Vector3(
		CAM_X + speed_fx * 1.4,
		focus.y + CAM_UP + speed_fx * 0.3,
		focus.z + CAM_BACK + speed_fx * 0.5,
	)
	var look := Vector3(
		focus.x * 0.3,
		focus.y + 0.7,
		focus.z - LOOK_AHEAD,
	)
	if state == State.TITLE:
		# Présentation : léger travelling latéral, surfeur et houle en reflet.
		cam_pos = Vector3(
			CAM_X + 1.6 + sin(elapsed * 0.22) * 0.9,
			focus.y + 3.8 + sin(elapsed * 0.37) * 0.3,
			focus.z + 7.6 + cos(elapsed * 0.18) * 0.7,
		)
		look = Vector3(focus.x * 0.3, focus.y + 1.3, focus.z - 9.0)
	elif state == State.PLAYING:
		cam_pos.y += sin(elapsed * 1.15) * 0.04 + speed_fx * 0.05

	camera_rig.position = camera_rig.position.lerp(cam_pos, minf(1.0, delta * 6.0))
	camera_rig.look_at(look, Vector3.UP)

	var target_fov := BASE_FOV
	if state == State.PLAYING:
		target_fov += speed_fx * 8.0 + absf(runner.carve) * 2.0
		if rush_time > 0.0:
			target_fov += 4.0
	camera.fov = lerpf(camera.fov, target_fov, minf(1.0, delta * 2.5))

	var roll := clampf(-runner.carve * 0.05, -0.06, 0.06)
	if state == State.PLAYING:
		roll += clampf(rush_time / maxf(RUSH_DURATION, 0.001), 0.0, 1.0) * 0.018
	camera.rotation.z = lerpf(camera.rotation.z, roll, minf(1.0, delta * 3.5))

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
	shield_charges = 0
	revive_available = false
	impulse_dir = 0.0
	impulse_time = 0.0
	_next_milestone = MILESTONE_EVERY
	over_shown = false
	over_delay = 0.0
	shake = 0.0
	touch_active = false
	touch_steer = 0.0
	pump_sign = 0.0
	_slide_held = false
	_rush_shown = 0.0
	_rush_active_shown = false

	track.reset()
	runner.reset()
	runner.position.z = 0.0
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
	# Hauteurs absolues : le sol ondule, chaque pièce est à sa propre houle.
	var ground := Wave.ground_at(distance)
	var runner_bottom: float = ground + float(runner.y)
	var runner_top: float = runner_bottom + (0.6 if runner.sliding else 1.28)

	for coin in track.coins:
		if bool(coin["taken"]):
			continue
		var d := float(coin["d"])
		if absf(d - distance) > reach:
			continue
		if absf(float(coin["x"]) - runner.x) > (1.35 if magnet else 0.82):
			continue
		var coin_y := Wave.ground_at(d) + float(coin["rel_y"])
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
			shield_charges = 1
			hud.announce("BOUCLIER !", Palette.LILAC)
			audio.play_sfx("ui", 1.1, -6.0)
		"revive":
			revive_available = true
			hud.announce("SECONDE CHANCE !", Palette.ORANGE)
			hud.flash(Palette.ORANGE, 0.2, 0.6)
			audio.play_sfx("record", 1.1, -5.0)
		_:
			bonus_score += STAR_POINTS
			rush_charge = minf(100.0, rush_charge + 8.0)
			hud.announce("ÉTOILE +%d" % STAR_POINTS, Palette.GOLD)
			audio.play_sfx("coin", 1.2, -5.0)
			hud.flash(Palette.GOLD, 0.1, 0.35)


func _check_collision() -> bool:
	if runner.invincible > 0.0:
		return false
	var hit: Dictionary = track.check_hit(runner.hitbox(), distance)
	if hit.is_empty():
		return false
	if shield_charges > 0:
		shield_charges -= 1
		runner.invincible = 1.5
		hud.announce("BOUCLIER !", Palette.LILAC)
		hud.flash(Palette.LILAC, 0.22, 0.45)
		audio.play_sfx("hit", 1.25, -7.0)
		shake = maxf(shake, 0.4)
		return false
	if revive_available:
		revive_available = false
		runner.invincible = 2.6
		rush_charge = minf(100.0, rush_charge + 30.0)
		hud.announce("REPARTI !", Palette.MINT)
		hud.flash(Palette.MINT, 0.28, 0.7)
		audio.play_sfx("record", 1.0, -4.0)
		shake = maxf(shake, 0.55)
		return false
	_die("hit")
	return true


func _check_milestone() -> void:
	if distance < _next_milestone:
		return
	_next_milestone += MILESTONE_EVERY
	var meters := int(_next_milestone)
	hud.announce("%d m !" % meters, Palette.CYAN)
	hud.flash(Palette.CYAN, 0.08, 0.4)
	audio.play_sfx("ui", 1.15, -8.0)


func _check_near_miss() -> void:
	for obstacle in track.obstacles:
		if bool(obstacle["passed"]):
			continue
		if float(obstacle["d"]) > distance - 0.1:
			continue
		obstacle["passed"] = true
		if not runner.alive:
			continue
		if absf(runner.x - float(obstacle["x"])) >= 1.25:
			continue
		bonus_score += NEAR_MISS_SCORE
		if rush_time <= 0.0:
			rush_charge = minf(100.0, rush_charge + 3.0)
		hud.flash(Palette.CYAN, 0.05, 0.22)


func _update_sector() -> void:
	var next_sector := int(distance / SECTOR_LENGTH)
	if next_sector == sector:
		return
	sector = next_sector
	_apply_accent(sector)
	var color := Palette.accent_for(sector)
	hud.announce("HOULE %02d" % (sector + 1), color)
	hud.flash(color, 0.16, 0.5)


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
	if runner.grounded and (runner.sliding or amount > 0.2) and distance > 4.0:
		rush_charge = minf(100.0, rush_charge + delta * (3.0 + maxf(amount, 0.7) * 9.0))
		var direction := signf(runner.carve)
		if pump_sign != 0.0 and direction != pump_sign and amount > 0.45:
			rush_charge = minf(100.0, rush_charge + FLOW_PUMP)
			shake = maxf(shake, 0.08)
		if amount > 0.35:
			pump_sign = direction
	else:
		rush_charge = maxf(0.0, rush_charge - delta * FLOW_DECAY)
		pump_sign = 0.0


func _on_trick(label: String, points: int) -> void:
	if not runner.alive:
		return
	bonus_score += points
	if rush_time <= 0.0:
		rush_charge = minf(100.0, rush_charge + 16.0)
	hud.announce("%s  +%d" % [label, points], Palette.GOLD)
	audio.play_sfx("rush", 1.08, -7.0)
	shake = maxf(shake, 0.22)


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
		if touch_active and drag_event.index == touch_index:
			_update_touch_steer(drag_event.position)
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			if mouse.pressed:
				_begin_pointer(-1, mouse.position)
			else:
				_end_pointer(-1, mouse.position)
	elif event is InputEventMouseMotion:
		if touch_active and touch_index == -1:
			_update_touch_steer((event as InputEventMouseMotion).position)
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo:
			_handle_key(key)


func _begin_pointer(index: int, at: Vector2) -> void:
	if state != State.PLAYING or touch_active:
		return
	touch_active = true
	touch_index = index
	touch_start = at
	touch_steer = 0.0


func _update_touch_steer(at: Vector2) -> void:
	var offset := at.x - touch_start.x
	if absf(offset) < 8.0:
		touch_steer = 0.0
	else:
		touch_steer = clampf(offset / 85.0, -1.0, 1.0)


func _end_pointer(index: int, at: Vector2) -> void:
	if not touch_active or index != touch_index:
		return
	touch_active = false
	touch_index = -1
	touch_steer = 0.0
	if state != State.PLAYING:
		return

	var drag := at - touch_start
	if drag.length() < TAP_MAX:
		runner.request_jump()
		return
	if absf(drag.y) > absf(drag.x) and drag.y > 0.0:
		if runner.request_slide():
			audio.play_sfx("slide", 0.95, -7.0)
	elif absf(drag.y) > absf(drag.x) and drag.y < 0.0:
		runner.request_jump()
	elif absf(drag.x) > 56.0:
		# Carve impulsé : le doigt repart, la planche continue un court instant —
		# on peut enchainer tap = saut sans lâcher le cap.
		impulse_dir = signf(drag.x)
		impulse_time = STEER_IMPULSE_TIME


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
