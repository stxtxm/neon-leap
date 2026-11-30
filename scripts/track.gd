extends Node3D
## Piste infinie : modules de 5 m, trous, cristaux, portiques, pièces et décor.
## La difficulté monte avec la distance, tout en gardant des fenêtres jouables.

signal near_miss(world_pos: Vector3)

const Palette = preload("res://scripts/palette.gd")
const GRID_SHADER = preload("res://shaders/grid.gdshader")
const RAIL_SHADER = preload("res://shaders/rail.gdshader")

const L := 5.0
const W := 8.6
const HALF_W := 4.3
const LANES := [-2.35, 0.0, 2.35]
const HORIZON := 175.0
const PRUNE_BEHIND := 32.0

const BOLD_FONT := preload("res://fonts/Rajdhani-Bold.ttf")

var rng := RandomNumberGenerator.new()
var seed_value := -1
var time := 0.0
var sector := 0
var accent := Palette.CYAN

var next_module := 0
var gap_remaining := 0
var last_gap_end := -100.0
var last_obstacle_d := -100.0
var next_obstacle_d := 42.0

var module_roots: Array[Dictionary] = []
var floor_ranges: Array[Vector2] = []
var debug_gaps: Array[Vector2] = []
var obstacles: Array[Dictionary] = []
var coins: Array[Dictionary] = []
var decor_anim: Array[Dictionary] = []

var materials: Dictionary = {}
var assets: Dictionary = {}


func _ready() -> void:
	_build_materials()
	_build_assets()


func reset(value: int = -1) -> void:
	seed_value = value
	if value == -1:
		rng.randomize()
	else:
		rng.seed = value
	for child in get_children():
		remove_child(child)
		child.queue_free()
	next_module = 0
	gap_remaining = 0
	last_gap_end = -100.0
	last_obstacle_d = -100.0
	next_obstacle_d = 42.0
	module_roots.clear()
	floor_ranges.clear()
	debug_gaps.clear()
	obstacles.clear()
	coins.clear()
	decor_anim.clear()
	sector = 0
	accent = Palette.accent_for(0)
	_apply_accent()
	# Préchauffe l'horizon pour éviter toute apparition sous les yeux.
	while next_module * L < HORIZON:
		_spawn_module(next_module)
		next_module += 1


func _process(delta: float) -> void:
	time += delta
	for coin in coins:
		if bool(coin["taken"]):
			continue
		var node: Node3D = coin["node"]
		if not is_instance_valid(node):
			continue
		var phase := float(coin["phase"])
		node.rotation.y = time * 2.4 + phase
		node.position.y = float(coin["base_y"]) + sin(time * 3.4 + phase) * 0.07
	for obstacle in obstacles:
		if not is_instance_valid(obstacle["node"]):
			continue
		if str(obstacle["type"]) == "drone":
			var base_y := float(obstacle["base_y"])
			obstacle["node"].position.y = base_y + sin(time * 2.4 + float(obstacle["phase"])) * 0.14
	for item in decor_anim:
		var node: Node3D = item["node"]
		if not is_instance_valid(node):
			continue
		node.position.y = float(item["base_y"]) + sin(time * float(item["speed"]) + float(item["phase"])) * float(item["amp"])
		node.rotation.y += delta * float(item["spin"])


func _build_materials() -> void:
	var floor_mat := Palette.standard(Color("#0d0a23"), Color("#241747"), 0.04, 0.45, 0.3)
	materials["floor"] = floor_mat
	materials["floor_dark"] = Palette.standard(Color("#070611"), Color("#120a2b"), 0.03, 0.3, 0.6)
	materials["rail"] = Palette.neon(accent, 3.6)
	materials["underglow"] = Palette.standard(Color("#160b2e"), accent, 1.3, 0.1, 0.4)
	materials["lip"] = Palette.neon(Palette.MAGENTA, 3.2)
	materials["block"] = Palette.standard(Color("#3b0a3d"), Palette.MAGENTA, 1.9, 0.55, 0.2)
	materials["block_core"] = Palette.neon(Color("#ffd8f8"), 5.0)
	materials["block_glow_ring"] = Palette.neon(Palette.MAGENTA, 2.8)
	materials["gate"] = Palette.standard(Color("#2a1330"), Color("#ff8a4c"), 0.55, 0.65, 0.3)
	materials["gate_glow"] = Palette.neon(Palette.ORANGE, 3.2)
	materials["gate_glass"] = Palette.glass(Palette.ORANGE, 0.14)
	materials["pillar"] = Palette.standard(Color("#200b38"), Color("#3b1a66"), 0.35, 0.6, 0.3)
	materials["pillar_glow"] = Palette.neon(Palette.MAGENTA, 3.0)
	materials["drone"] = Palette.standard(Color("#19162e"), Palette.LILAC, 0.4, 0.8, 0.2)
	materials["drone_glow"] = Palette.neon(Palette.MAGENTA, 3.6)
	materials["coin"] = Palette.standard(Palette.GOLD, Palette.GOLD, 3.4, 0.7, 0.18)
	materials["coin_core"] = Palette.neon(Color("#fff4c9"), 5.0)
	materials["rock"] = Palette.standard(Color("#160f2c"), Color("#241640"), 0.08, 0.25, 0.75)
	materials["decor_glow"] = Palette.neon(accent, 2.2)
	materials["arch"] = Palette.standard(Color("#120c25"), Palette.LILAC, 0.25, 0.5, 0.35)
	materials["arch_glow"] = Palette.neon(accent, 3.0)

	var grid_mat := ShaderMaterial.new()
	grid_mat.shader = GRID_SHADER
	grid_mat.set_shader_parameter("line_color", accent)
	grid_mat.set_shader_parameter("strength", 0.5)
	grid_mat.set_shader_parameter("use_lanes", true)
	grid_mat.set_shader_parameter("rows", 4.0)
	grid_mat.set_shader_parameter("scroll_speed", 0.32)
	materials["grid"] = grid_mat

	var rail_mat := ShaderMaterial.new()
	rail_mat.shader = RAIL_SHADER
	rail_mat.set_shader_parameter("rail_color", accent)
	rail_mat.set_shader_parameter("strength", 0.95)
	materials["rail_beam"] = rail_mat


func _build_assets() -> void:
	var slab := BoxMesh.new()
	slab.size = Vector3(W, 0.5, L)
	assets["slab"] = slab

	var grid_plane := PlaneMesh.new()
	grid_plane.size = Vector2(W, L)
	assets["grid"] = grid_plane

	var rail := BoxMesh.new()
	rail.size = Vector3(0.085, 0.085, L)
	assets["rail"] = rail

	var rail_wall := QuadMesh.new()
	rail_wall.size = Vector2(L, 1.65)
	assets["rail_wall"] = rail_wall

	var under := BoxMesh.new()
	under.size = Vector3(W + 0.34, 0.07, L)
	assets["under"] = under

	var lip := BoxMesh.new()
	lip.size = Vector3(W, 0.1, 0.24)
	assets["lip"] = lip

	var crystal := CylinderMesh.new()
	crystal.top_radius = 0.04
	crystal.bottom_radius = 0.58
	crystal.height = 1.6
	crystal.radial_segments = 5
	crystal.rings = 1
	assets["crystal"] = crystal

	var block_ring := TorusMesh.new()
	block_ring.inner_radius = 0.62
	block_ring.outer_radius = 0.72
	block_ring.rings = 24
	block_ring.ring_segments = 4
	assets["block_ring"] = block_ring

	var gate_post := BoxMesh.new()
	gate_post.size = Vector3(0.16, 2.75, 0.18)
	assets["gate_post"] = gate_post

	var gate_strip := BoxMesh.new()
	gate_strip.size = Vector3(0.055, 2.55, 0.07)
	assets["gate_strip"] = gate_strip

	var gate_beam := BoxMesh.new()
	gate_beam.size = Vector3(2.3, 0.3, 0.36)
	assets["gate_beam"] = gate_beam

	var gate_screen := QuadMesh.new()
	gate_screen.size = Vector2(1.9, 0.62)
	assets["gate_screen"] = gate_screen

	var gate_laser := BoxMesh.new()
	gate_laser.size = Vector3(2.0, 0.045, 0.06)
	assets["gate_laser"] = gate_laser

	var pillar := BoxMesh.new()
	pillar.size = Vector3(0.9, 4.4, 0.72)
	assets["pillar"] = pillar

	var pillar_strip := BoxMesh.new()
	pillar_strip.size = Vector3(0.075, 4.4, 0.1)
	assets["pillar_strip"] = pillar_strip

	var pillar_ring := TorusMesh.new()
	pillar_ring.inner_radius = 0.62
	pillar_ring.outer_radius = 0.72
	pillar_ring.rings = 24
	pillar_ring.ring_segments = 4
	assets["pillar_ring"] = pillar_ring

	var drone := SphereMesh.new()
	drone.radius = 0.34
	drone.height = 0.68
	drone.radial_segments = 10
	drone.rings = 5
	assets["drone"] = drone

	var drone_ring := TorusMesh.new()
	drone_ring.inner_radius = 0.45
	drone_ring.outer_radius = 0.54
	drone_ring.rings = 24
	drone_ring.ring_segments = 6
	assets["drone_ring"] = drone_ring

	var coin := SphereMesh.new()
	coin.radius = 0.2
	coin.height = 0.42
	coin.radial_segments = 4
	coin.rings = 4
	assets["coin"] = coin

	var arch_post := BoxMesh.new()
	arch_post.size = Vector3(0.42, 7.0, 0.42)
	assets["arch_post"] = arch_post

	var arch_beam := BoxMesh.new()
	arch_beam.size = Vector3(11.8, 0.4, 0.5)
	assets["arch_beam"] = arch_beam

	var arch_strip := BoxMesh.new()
	arch_strip.size = Vector3(0.08, 6.4, 0.08)
	assets["arch_strip"] = arch_strip

	var arch_bar := BoxMesh.new()
	arch_bar.size = Vector3(11.4, 0.06, 0.5)
	assets["arch_bar"] = arch_bar

	var rock := SphereMesh.new()
	rock.radius = 1.0
	rock.height = 2.0
	rock.radial_segments = 7
	rock.rings = 3
	assets["rock"] = rock

	var ring := TorusMesh.new()
	ring.inner_radius = 1.35
	ring.outer_radius = 1.55
	ring.rings = 20
	ring.ring_segments = 5
	assets["decor_ring"] = ring


func _apply_accent() -> void:
	if materials.is_empty():
		return
	var rail_mat: StandardMaterial3D = materials["rail"]
	rail_mat.albedo_color = accent
	rail_mat.emission = accent
	var under: StandardMaterial3D = materials["underglow"]
	under.emission = accent
	var decor: StandardMaterial3D = materials["decor_glow"]
	decor.albedo_color = accent
	decor.emission = accent
	var arch: StandardMaterial3D = materials["arch_glow"]
	arch.albedo_color = accent
	arch.emission = accent
	var grid: ShaderMaterial = materials["grid"]
	grid.set_shader_parameter("line_color", accent)
	var beam: ShaderMaterial = materials["rail_beam"]
	beam.set_shader_parameter("rail_color", accent)


func set_sector(value: int) -> void:
	sector = value
	accent = Palette.accent_for(value)
	_apply_accent()


# ---------------------------------------------------------------- collisions

func has_floor(distance: float) -> bool:
	for gap in debug_gaps:
		if distance >= gap.x and distance <= gap.y:
			return false
	for span in floor_ranges:
		if distance >= span.x and distance < span.y:
			return true
	return false


func check_hit(hitbox: Dictionary, distance: float) -> Dictionary:
	var top: float = float(hitbox["y"]) + float(hitbox["top"])
	for obstacle in obstacles:
		if float(distance) < float(obstacle["d"]) - float(obstacle["half_z"]) - 0.4:
			continue
		if float(distance) > float(obstacle["d"]) + float(obstacle["half_z"]) + 0.4:
			continue
		if absf(float(hitbox["x"]) - float(obstacle["x"])) > float(obstacle["half_w"]) + float(hitbox["half_w"]):
			continue
		if top <= float(obstacle["y_min"]) or float(hitbox["y"]) >= float(obstacle["y_max"]):
			continue
		return obstacle
	return {}


# ---------------------------------------------------------------- génération

func ensure_ahead(distance: float) -> void:
	var target := int((distance + HORIZON) / L) + 1
	var budget := 6
	while next_module <= target and budget > 0:
		_spawn_module(next_module)
		next_module += 1
		budget -= 1
	_prune(distance)


func _spawn_module(index: int) -> void:
	var d0 := float(index) * L
	var root := Node3D.new()
	root.name = "Module%d" % index
	add_child(root)
	module_roots.append({"root": root, "d0": d0})

	# Suite d'un trou déjà commencé.
	if gap_remaining > 0:
		gap_remaining -= 1
		if gap_remaining == 0:
			_spawn_gap_lip(root, d0 + L)
		_maybe_arch(root, index, d0)
		return

	# Nouveau trou ?
	if _can_open_gap(d0):
		var gap_modules := 1
		if d0 > 480.0 and rng.randf() < 0.32:
			gap_modules = 2
		gap_remaining = gap_modules - 1
		_spawn_gap_lip(root, d0)
		if gap_remaining == 0:
			_spawn_gap_lip(root, d0 + L)
		var gap_end := d0 + gap_modules * L
		_spawn_coin_arc(LANES[1], d0 - 1.4, gap_end - d0 + 3.6, 6, 1.25)
		last_gap_end = gap_end
		next_obstacle_d = maxf(next_obstacle_d, gap_end + 11.0)
		_maybe_decor(root, index, d0, gap_modules)
		_maybe_arch(root, index, d0)
		return

	_build_floor(root, d0)
	_maybe_decor(root, index, d0)
	_maybe_arch(root, index, d0)
	_maybe_obstacle(root, d0)
	_maybe_coin_row(d0)


func _can_open_gap(d0: float) -> bool:
	if d0 < 95.0:
		return false
	if d0 - last_gap_end < 34.0:
		return false
	if d0 - last_obstacle_d < 18.0:
		return false
	var chance := clampf(0.045 + d0 / 1800.0 * 0.19, 0.045, 0.24)
	return rng.randf() < chance


func _build_floor(root: Node3D, d0: float) -> void:
	var center := Vector3(0, 0, -d0 - L * 0.5)
	_mesh(assets["slab"], materials["floor"], root, center + Vector3(0, -0.27, 0))
	_mesh(assets["under"], materials["underglow"], root, center + Vector3(0, -0.56, 0), Vector3.ZERO, false)
	_mesh(assets["grid"], materials["grid"], root, center + Vector3(0, 0.012, 0), Vector3.ZERO, false)
	for side in [-1.0, 1.0]:
		_mesh(assets["rail"], materials["rail"], root,
			center + Vector3(side * (HALF_W - 0.05), 0.05, 0), Vector3.ZERO, false)
		_mesh(assets["rail_wall"], materials["rail_beam"], root,
			center + Vector3(side * (HALF_W + 0.02), 0.84, 0), Vector3(0, side * PI * 0.5, 0), false)
	_add_floor_range(d0, d0 + L)


func _add_floor_range(start_d: float, end_d: float) -> void:
	if not floor_ranges.is_empty():
		var last: Vector2 = floor_ranges[floor_ranges.size() - 1]
		if absf(last.y - start_d) < 0.001:
			last.y = end_d
			floor_ranges[floor_ranges.size() - 1] = last
			return
	floor_ranges.append(Vector2(start_d, end_d))


func _spawn_gap_lip(root: Node3D, at_d: float) -> void:
	var pos := Vector3(0, 0.03, -at_d)
	_mesh(assets["lip"], materials["lip"], root, pos, Vector3.ZERO, false)
	_halo(root, pos + Vector3(-3.2, 0.5, 0), 2.4, Palette.MAGENTA, 0.4)
	_halo(root, pos + Vector3(3.2, 0.5, 0), 2.4, Palette.MAGENTA, 0.4)


func _maybe_obstacle(root: Node3D, d0: float) -> void:
	if d0 < 45.0 or d0 < next_obstacle_d or d0 < last_gap_end + 8.0:
		return
	var chance := clampf(0.3 + d0 / 2400.0, 0.3, 0.62)
	if rng.randf() > chance:
		return
	var center := d0 + L * 0.5
	var roll := rng.randf()
	var extra_spacing := 0.0
	if d0 > 250.0 and roll > 0.88:
		# Deux obstacles, une seule voie libre.
		var free_lane := rng.randi_range(0, 2)
		var lanes: Array[int] = []
		for lane in 3:
			if lane != free_lane:
				lanes.append(lane)
		var pair_type := "block" if rng.randf() < 0.62 else "gate"
		for lane in lanes:
			_spawn_obstacle(pair_type, lane, center + rng.randf_range(-0.7, 0.7))
		_spawn_coin_row_in_lane(free_lane, d0)
	elif roll > 0.8:
		_make_pillar_sequence(root, d0, center)
		extra_spacing = L * 1.7
	elif roll > 0.56:
		var lane := rng.randi_range(0, 2)
		_spawn_obstacle("pillar", lane, center)
		_spawn_coin_row_in_lane((lane + 1) % 3, d0)
	elif roll > 0.32:
		var lane := rng.randi_range(0, 2)
		_spawn_obstacle("gate", lane, center)
		for i in 3:
			_spawn_coin(LANES[lane], 0.85, center - 1.2 + i * 1.2)
	elif roll > 0.16:
		var lane := rng.randi_range(0, 2)
		_spawn_obstacle("drone", lane, center)
		_spawn_coin_arc(LANES[lane], center - 4.6, 9.2, 5, 0.9)
	else:
		var lane := rng.randi_range(0, 2)
		_spawn_obstacle("block", lane, center)
		_spawn_coin_arc(LANES[lane], center - 4.6, 9.2, 5, 1.0)
	last_obstacle_d = center + extra_spacing
	next_obstacle_d = center + extra_spacing + rng.randf_range(11.0, 18.0) - minf(d0 * 0.004, 3.0)


func _make_pillar_sequence(_root: Node3D, d0: float, center: float) -> void:
	var lane := rng.randi_range(0, 2)
	_spawn_obstacle("pillar", lane, center)
	var next_lane := (lane + 1 + rng.randi_range(0, 1)) % 3
	_spawn_obstacle("block", next_lane, center + L * 1.7)
	_spawn_coin_row_in_lane((next_lane + 1) % 3, d0)


func _maybe_coin_row(d0: float) -> void:
	if rng.randf() > 0.55:
		return
	var lane := rng.randi_range(0, 2)
	_spawn_coin_row_in_lane(lane, d0)


func _spawn_coin_row_in_lane(lane: int, d0: float) -> void:
	for i in 2:
		_spawn_coin(LANES[lane], 1.02, d0 + 0.9 + i * 2.0)


func _spawn_coin_arc(x: float, start_d: float, span: float, count: int, apex: float) -> void:
	for i in count:
		var t := float(i) / float(maxi(1, count - 1))
		var d := start_d + t * span
		var y := 1.0 + sin(t * PI) * apex
		_spawn_coin(x, y, d)


func _spawn_coin(x: float, y: float, d: float) -> void:
	var node := Node3D.new()
	node.position = Vector3(x, y, -d)
	add_child(node)
	var gem := _mesh(assets["coin"], materials["coin"], node, Vector3.ZERO, Vector3(0, 0, PI * 0.25), false,
		Vector3(1.0, 1.25, 1.0))
	gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core := _mesh(assets["coin"], materials["coin_core"], node, Vector3.ZERO, Vector3(0, 0, PI * 0.25), false,
		Vector3(0.45, 0.62, 0.45))
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo(node, Vector3.ZERO, 1.0, Palette.GOLD, 0.55, 2.0)
	coins.append({
		"node": node,
		"d": d,
		"x": x,
		"base_y": y,
		"y": y,
		"phase": rng.randf() * TAU,
		"taken": false,
	})


func _spawn_obstacle(type: String, lane: int, d: float) -> void:
	var node := Node3D.new()
	var lane_x: float = LANES[lane]
	node.position = Vector3(lane_x, 0, -d)
	add_child(node)
	var data := {
		"node": node,
		"type": type,
		"lane": lane,
		"x": lane_x,
		"d": d,
		"passed": false,
		"grazed": false,
		"base_y": 0.0,
		"phase": rng.randf() * TAU,
		"half_w": 0.6,
		"half_z": 0.5,
		"y_min": 0.0,
		"y_max": 1.45,
	}

	match type:
		"block":
			var crystal := _mesh(assets["crystal"], materials["block"], node,
				Vector3(0, 0.78, 0), Vector3(0, rng.randf() * TAU, 0.07))
			crystal.scale = Vector3(1.0, 1.0, 0.85)
			var shard := _mesh(assets["crystal"], materials["block"], node,
				Vector3(0.4, 0.4, 0.22), Vector3(0.12, rng.randf() * TAU, -0.4))
			shard.scale = Vector3(0.52, 0.5, 0.52)
			var core := _mesh(assets["crystal"], materials["block_core"], node,
				Vector3(0, 0.72, 0), Vector3(0, 0.4, 0.07), false, Vector3(0.28, 0.55, 0.24))
			core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var ring := _mesh(assets["block_ring"], materials["block_glow_ring"], node,
				Vector3(0, 0.02, 0), Vector3.ZERO, false)
			ring.scale = Vector3(1.1, 1.0, 1.1)
			_halo(node, Vector3(0, 0.8, 0), 2.7, Palette.MAGENTA, 0.42)
			data["half_w"] = 0.64
			data["half_z"] = 0.52
			data["y_max"] = 1.45
		"gate":
			for side in [-1.0, 1.0]:
				_mesh(assets["gate_post"], materials["gate"], node,
					Vector3(side * 1.08, 1.37, 0))
				_mesh(assets["gate_strip"], materials["gate_glow"], node,
					Vector3(side * 1.08, 1.3, -0.1), Vector3.ZERO, false)
			_mesh(assets["gate_beam"], materials["gate"], node, Vector3(0, 2.05, 0))
			var screen := _mesh(assets["gate_screen"], materials["gate_glass"], node,
				Vector3(0, 1.55, 0.02), Vector3.ZERO, false)
			screen.scale = Vector3(1.0, 1.0, 1.0)
			_mesh(assets["gate_laser"], materials["gate_glow"], node,
				Vector3(0, 1.12, 0), Vector3.ZERO, false)
			_halo(node, Vector3(0, 1.5, 0), 2.8, Palette.ORANGE, 0.34)
			data["half_w"] = 1.02
			data["half_z"] = 0.36
			data["y_min"] = 1.05
			data["y_max"] = 2.5
		"pillar":
			_mesh(assets["pillar"], materials["pillar"], node, Vector3(0, 2.2, 0))
			for side in [-1.0, 1.0]:
				_mesh(assets["pillar_strip"], materials["pillar_glow"], node,
					Vector3(side * 0.46, 2.2, -0.33), Vector3.ZERO, false)
			for height in [1.05, 2.55, 3.8]:
				_mesh(assets["pillar_ring"], materials["pillar_glow"], node,
					Vector3(0, height, 0), Vector3.ZERO, false)
			_halo(node, Vector3(0, 1.2, 0), 2.8, Palette.MAGENTA, 0.32)
			data["half_w"] = 0.52
			data["half_z"] = 0.46
			data["y_max"] = 4.4
		"drone":
			var shell := _mesh(assets["drone"], materials["drone"], node, Vector3(0, 1.05, 0))
			shell.scale = Vector3(1.0, 0.9, 1.0)
			for tilt in [0.0, PI * 0.5]:
				var ring := _mesh(assets["drone_ring"], materials["drone_glow"], node,
					Vector3(0, 1.05, 0), Vector3(tilt, 0, 0), false)
				ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var eye := _mesh(assets["drone"], materials["drone_glow"], node,
				Vector3(0, 1.05, -0.24), Vector3.ZERO, false, Vector3(0.4, 0.4, 0.4))
			eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_halo(node, Vector3(0, 1.05, 0), 2.4, Palette.MAGENTA, 0.4)
			data["half_w"] = 0.58
			data["half_z"] = 0.46
			data["y_min"] = 0.5
			data["y_max"] = 1.6
			data["base_y"] = 0.0

	obstacles.append(data)


# ---------------------------------------------------------------- décor

func _maybe_decor(root: Node3D, index: int, d0: float, gap_modules: int = 0) -> void:
	if index % 2 == 0 and gap_modules == 0:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var base_x := side * rng.randf_range(5.4, 7.6)
		var cluster := rng.randi_range(1, 3)
		for i in cluster:
			var height := rng.randf_range(1.2, 4.6)
			var crystal := _mesh(assets["crystal"], materials["rock"], root,
				Vector3(base_x + rng.randf_range(-0.8, 0.8), height * 0.5 - 0.3, -d0 - rng.randf_range(0.5, 4.5)),
				Vector3(rng.randf_range(-0.15, 0.15), rng.randf() * TAU, rng.randf_range(-0.25, 0.25)))
			crystal.scale = Vector3(rng.randf_range(0.7, 1.4), height / 1.6, rng.randf_range(0.7, 1.4))
			if rng.randf() < 0.55:
				var tip := _mesh(assets["crystal"], materials["decor_glow"], root,
					crystal.position + Vector3(0, height * 0.42, 0), Vector3.ZERO, false,
					Vector3(0.22, 0.22, 0.22))
				tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_halo(root, Vector3(base_x, 1.4, -d0 - 2.2), 4.5, accent, 0.18)

	if index % 13 == 6:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var island := Node3D.new()
		var at := Vector3(side * rng.randf_range(9.0, 13.0), rng.randf_range(4.5, 6.5), -d0 - 2.0)
		island.position = at
		add_child(island)
		var rock := _mesh(assets["rock"], materials["rock"], island, Vector3.ZERO,
			Vector3(0.2, rng.randf() * TAU, 0.1))
		rock.scale = Vector3(rng.randf_range(1.8, 3.0), rng.randf_range(0.5, 0.9), rng.randf_range(1.8, 3.0))
		var ring := _mesh(assets["decor_ring"], materials["decor_glow"], island, Vector3(0, 0.2, 0),
			Vector3.ZERO, false)
		ring.scale = Vector3(1.2, 1.2, 1.2)
		_halo(island, Vector3(0, 0.4, 0), 5.0, accent, 0.15)
		decor_anim.append({
			"node": island,
			"base_y": at.y,
			"phase": rng.randf() * TAU,
			"speed": rng.randf_range(0.5, 1.1),
			"amp": rng.randf_range(0.15, 0.45),
			"spin": rng.randf_range(-0.12, 0.12),
		})


func _maybe_arch(root: Node3D, index: int, d0: float) -> void:
	if index < 6 or index % 8 != 5:
		return
	var center_z := -d0 - L * 0.5
	for side in [-1.0, 1.0]:
		_mesh(assets["arch_post"], materials["arch"], root,
			Vector3(side * 5.9, 3.5, center_z))
		_mesh(assets["arch_strip"], materials["arch_glow"], root,
			Vector3(side * 5.9, 3.3, center_z - 0.22), Vector3.ZERO, false)
	_mesh(assets["arch_beam"], materials["arch"], root, Vector3(0, 6.9, center_z))
	_mesh(assets["arch_bar"], materials["arch_glow"], root,
		Vector3(0, 6.68, center_z - 0.28), Vector3.ZERO, false)
	_halo(root, Vector3(0, 6.6, center_z), 5.0, accent, 0.2)

	var label := Label3D.new()
	label.text = "NEON LEAP" if index % 16 == 5 else "SECTEUR %02d" % (sector + 1)
	label.font = BOLD_FONT
	label.font_size = 64
	label.pixel_size = 0.012
	label.outline_size = 14
	label.outline_modulate = Color(0.02, 0.005, 0.06, 0.95)
	label.modulate = accent
	label.position = Vector3(0, 5.65, center_z + 0.3)
	root.add_child(label)


# ---------------------------------------------------------------- helpers

func _mesh(mesh: Mesh, material: Material, parent: Node3D, at: Vector3,
		rot: Vector3 = Vector3.ZERO, shadows: bool = true,
		scale_value: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.rotation = rot
	instance.scale = scale_value
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func _halo(parent: Node3D, at: Vector3, size: float, color: Color,
		strength: float, power: float = 2.2) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var halo := MeshInstance3D.new()
	halo.mesh = quad
	halo.material_override = Palette.glow_material(color, strength, power)
	halo.position = at
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.extra_cull_margin = 4.0
	parent.add_child(halo)
	return halo


func _prune(distance: float) -> void:
	for i in range(module_roots.size() - 1, -1, -1):
		var entry: Dictionary = module_roots[i]
		if float(entry["d0"]) + L < distance - PRUNE_BEHIND:
			var root: Node3D = entry["root"]
			if is_instance_valid(root):
				root.queue_free()
			module_roots.remove_at(i)
	for i in range(obstacles.size() - 1, -1, -1):
		var obstacle: Dictionary = obstacles[i]
		if float(obstacle["d"]) < distance - PRUNE_BEHIND:
			var node: Node3D = obstacle["node"]
			if is_instance_valid(node):
				node.queue_free()
			obstacles.remove_at(i)
	for i in range(coins.size() - 1, -1, -1):
		var coin: Dictionary = coins[i]
		if bool(coin["taken"]) or float(coin["d"]) < distance - 12.0:
			var node: Node3D = coin["node"]
			if is_instance_valid(node):
				node.queue_free()
			coins.remove_at(i)
	for i in range(floor_ranges.size() - 1, -1, -1):
		if floor_ranges[i].y < distance - 60.0:
			floor_ranges.remove_at(i)
	for i in range(decor_anim.size() - 1, -1, -1):
		if not is_instance_valid(decor_anim[i]["node"]):
			decor_anim.remove_at(i)


# ---------------------------------------------------------------- helpers de test

func debug_spawn_obstacle(type: String, lane: int, d: float) -> void:
	_spawn_obstacle(type, lane, d)


func debug_spawn_coin(x: float, y: float, d: float) -> void:
	_spawn_coin(x, y, d)


func debug_force_gap(from_d: float, to_d: float) -> void:
	debug_gaps.append(Vector2(from_d, to_d))


func debug_clear_debug_gaps() -> void:
	debug_gaps.clear()
