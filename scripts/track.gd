extends Node3D
## Vague infinie : ruban d'eau qui ondule, coquillages et bonus. AUCUN
## obstacle — le gameplay est 100% tricks : le surfeur glisse sur la houle,
## enchaîne les figures et marque des points. `dir` choisit le sens de
## défilement (+1 = vers -z, -1 = vers +z) ; il est appliqué à toutes les
## positions monde (-d * dir) pendant que la physique reste en espace d.

const Palette = preload("res://scripts/palette.gd")
const Wave = preload("res://scripts/wave.gd")
const WATER_SHADER = preload("res://shaders/water.gdshader")
const FOAM_SHADER = preload("res://shaders/foam.gdshader")

const L := 5.0
const W := 13.0
const HALF_W := 6.5
const HORIZON := 140.0
const PRUNE_BEHIND := 40.0

var rng := RandomNumberGenerator.new()
var seed_value := -1
var time := 0.0
var sector := 0
var accent := Palette.CYAN
## +1 : le run avance vers -z (droite à l'écran). -1 : vers +z (gauche).
var dir := 1.0

var next_module := 0
var last_pickup_d := -100.0

var module_roots: Array[Dictionary] = []
var floor_ranges: Array[Vector2] = []
var debug_gaps: Array[Vector2] = []
var coins: Array[Dictionary] = []
var pickups: Array[Dictionary] = []
var decor_anim: Array[Dictionary] = []

var materials: Dictionary = {}
var assets: Dictionary = {}


func _ready() -> void:
	_build_materials()
	_build_assets()


func reset(value: int = -1, dir_value: float = 1.0, start_d: float = 0.0) -> void:
	seed_value = value
	dir = dir_value
	if value == -1:
		rng.randomize()
	else:
		rng.seed = value
	for child in get_children():
		remove_child(child)
		child.queue_free()
	# Modules autour de start_d : reconstruction à mi-parcours possible
	# (changement de sens de la houle en cours de run).
	next_module = int(start_d / L) - 4
	last_pickup_d = -100.0
	module_roots.clear()
	floor_ranges.clear()
	debug_gaps.clear()
	coins.clear()
	pickups.clear()
	decor_anim.clear()
	sector = 0
	accent = Palette.accent_for(0)
	_apply_accent()
	while next_module * L < start_d + HORIZON:
		_spawn_module(next_module)
		next_module += 1


func _process(delta: float) -> void:
	time += delta
	# La houle voyage : pièces et bonus suivent la hauteur du sol au temps t.
	for coin in coins:
		if bool(coin["taken"]):
			continue
		var node: Node3D = coin["node"]
		if not is_instance_valid(node):
			continue
		var phase := float(coin["phase"])
		node.rotation.y = time * 2.2 + phase
		node.position.y = Wave.ground_at(float(coin["d"]), time) \
			+ float(coin["rel_y"]) + sin(time * 3.1 + phase) * 0.08
	for pickup in pickups:
		if bool(pickup["taken"]):
			continue
		var pnode: Node3D = pickup["node"]
		if not is_instance_valid(pnode):
			continue
		var pphase := float(pickup["phase"])
		pnode.rotation.y = time * 1.8 + pphase
		pnode.position.y = Wave.ground_at(float(pickup["d"]), time) \
			+ float(pickup["rel_y"]) + sin(time * 2.6 + pphase) * 0.12
	for item in decor_anim:
		var node: Node3D = item["node"]
		if not is_instance_valid(node):
			continue
		node.position.y = float(item["base_y"]) + sin(time * float(item["speed"]) + float(item["phase"])) * float(item["amp"])
		node.rotation.y += delta * float(item["spin"])


func _build_materials() -> void:
	var water := ShaderMaterial.new()
	water.shader = WATER_SHADER
	water.set_shader_parameter("deep_color", Color("#5aa8a4"))
	water.set_shader_parameter("mid_color", Color("#93d2c7"))
	water.set_shader_parameter("crest_color", Color("#c8ebe2"))
	water.set_shader_parameter("foam_color", Palette.FOAM)
	water.set_shader_parameter("sun_color", Color("#ffe9c4"))
	water.set_shader_parameter("accent_color", accent)
	water.set_shader_parameter("height_low", -2.6)
	water.set_shader_parameter("height_high", 1.7)
	water.set_shader_parameter("flow_speed", 0.85)
	water.set_shader_parameter("foam_amount", 0.07)
	water.set_shader_parameter("crest_from", 0.55)
	water.set_shader_parameter("crest_span", 1.3)
	water.set_shader_parameter("sun_power", 1.0)
	water.set_shader_parameter("flat_mode", false)
	water.set_shader_parameter("wave_dir", dir)
	water.set_shader_parameter("wave_speed", Wave.WAVE_SPEED)
	materials["water"] = water

	materials["water_deep"] = Palette.standard(Color("#cfe9e2"), Color("#dff2ec"), 0.05, 0.0, 0.85)
	materials["reef"] = Palette.standard(Color("#e4efe8"), Color("#eef6f0"), 0.04, 0.0, 0.9)
	materials["rock"] = Palette.standard(Color("#dccdb6"), Color("#e8dcc8"), 0.12, 0.0, 0.8)
	materials["rock_wet"] = Palette.standard(Color("#bcd8cf"), Color("#cfe6dd"), 0.15, 0.0, 0.6)
	materials["foam_static"] = Palette.neon(Palette.FOAM, 0.9)
	materials["wood"] = Palette.standard(Color("#d9b48f"), Color("#e6c8a4"), 0.06, 0.0, 0.85)
	materials["rope"] = Palette.standard(Color("#efe0c8"), Color("#f4e8d2"), 0.05, 0.0, 0.9)
	materials["buoy"] = Palette.standard(Palette.MAGENTA, Palette.MAGENTA, 0.4, 0.0, 0.55)
	materials["buoy_band"] = Palette.standard(Color("#7a6a58"), Color("#7a6a58"), 0.1, 0.0, 0.6)
	materials["jelly"] = Palette.glass(Palette.MINT.lerp(Palette.CYAN, 0.5), 0.35)
	materials["jelly_glow"] = Palette.neon(Palette.CYAN, 1.0)
	materials["shell"] = Palette.standard(Color("#ffe2b0"), Palette.GOLD, 0.7, 0.0, 0.55)
	materials["shell_core"] = Palette.neon(Color("#ffd98f"), 0.9)
	materials["palm"] = Palette.standard(Color("#8fb99b"), Color("#a9cdb4"), 0.05, 0.0, 0.85)
	materials["palm_trunk"] = Palette.standard(Color("#c8a181"), Color("#d6b494"), 0.0, 0.0, 0.9)
	materials["island"] = Palette.standard(Color("#cfe4da"), Color("#dff0e6"), 0.1, 0.0, 0.9)

	var foam := ShaderMaterial.new()
	foam.shader = FOAM_SHADER
	foam.set_shader_parameter("foam_color", Palette.FOAM)
	foam.set_shader_parameter("strength", 0.55)
	foam.set_shader_parameter("flow", 2.6)
	foam.set_shader_parameter("dashes", 1.0)
	materials["foam"] = foam

	var foam_cross := ShaderMaterial.new()
	foam_cross.shader = FOAM_SHADER
	foam_cross.set_shader_parameter("foam_color", Palette.FOAM)
	foam_cross.set_shader_parameter("strength", 0.7)
	foam_cross.set_shader_parameter("flow", 1.4)
	foam_cross.set_shader_parameter("dashes", 0.0)
	materials["foam_cross"] = foam_cross

	# Matériaux des bonus : pastels lumineux, toujours lisibles sur l'eau.
	materials["pickup_boost"] = Palette.neon(Palette.GOLD, 1.1)
	materials["pickup_magnet"] = Palette.neon(Palette.MAGENTA, 1.1)
	materials["pickup_shield"] = Palette.neon(Palette.LILAC, 1.1)
	materials["pickup_revive"] = Palette.neon(Palette.ORANGE, 1.2)
	materials["pickup_star"] = Palette.neon(Color("#ffd98f"), 1.0)
	materials["pickup_ring"] = Palette.glass(Palette.FOAM, 0.22)


func _build_assets() -> void:
	assets["surface"] = _build_surface_mesh()

	var foam_edge := PlaneMesh.new()
	foam_edge.size = Vector2(0.55, L)
	assets["foam_edge"] = foam_edge

	var foam_cross := PlaneMesh.new()
	foam_cross.size = Vector2(W, 0.75)
	assets["foam_cross"] = foam_cross

	var rock := CylinderMesh.new()
	rock.top_radius = 0.04
	rock.bottom_radius = 0.78
	rock.height = 1.7
	rock.radial_segments = 5
	rock.rings = 1
	assets["rock"] = rock

	var jelly := SphereMesh.new()
	jelly.radius = 0.4
	jelly.height = 0.5
	jelly.radial_segments = 10
	jelly.rings = 5
	assets["jelly"] = jelly

	var tentacle := BoxMesh.new()
	tentacle.size = Vector3(0.035, 0.7, 0.035)
	assets["jelly_tentacle"] = tentacle

	var shell := SphereMesh.new()
	shell.radius = 0.2
	shell.height = 0.3
	shell.radial_segments = 8
	shell.rings = 4
	assets["shell"] = shell

	var shell_rim := TorusMesh.new()
	shell_rim.inner_radius = 0.16
	shell_rim.outer_radius = 0.22
	shell_rim.rings = 12
	shell_rim.ring_segments = 4
	assets["shell_rim"] = shell_rim

	var buoy := SphereMesh.new()
	buoy.radius = 0.28
	buoy.height = 0.56
	buoy.radial_segments = 10
	buoy.rings = 5
	assets["buoy"] = buoy

	var buoy_band := TorusMesh.new()
	buoy_band.inner_radius = 0.24
	buoy_band.outer_radius = 0.3
	buoy_band.rings = 12
	buoy_band.ring_segments = 4
	assets["buoy_band"] = buoy_band

	var palm_trunk := CylinderMesh.new()
	palm_trunk.top_radius = 0.1
	palm_trunk.bottom_radius = 0.17
	palm_trunk.height = 3.4
	palm_trunk.radial_segments = 6
	assets["palm_trunk"] = palm_trunk

	var palm_leaf := BoxMesh.new()
	palm_leaf.size = Vector3(0.11, 0.04, 1.6)
	assets["palm_leaf"] = palm_leaf

	var islet := CylinderMesh.new()
	islet.top_radius = 0.0
	islet.bottom_radius = 1.8
	islet.height = 1.8
	islet.radial_segments = 6
	islet.rings = 1
	assets["islet"] = islet

	var pickup_ring := TorusMesh.new()
	pickup_ring.inner_radius = 0.52
	pickup_ring.outer_radius = 0.72
	pickup_ring.rings = 16
	pickup_ring.ring_segments = 8
	assets["pickup_ring"] = pickup_ring

	var pickup_star := SphereMesh.new()
	pickup_star.radius = 0.3
	pickup_star.height = 0.6
	pickup_star.radial_segments = 8
	assets["pickup_star"] = pickup_star


func _apply_accent() -> void:
	if materials.is_empty():
		return
	var water: ShaderMaterial = materials["water"]
	water.set_shader_parameter("accent_color", accent)
	water.set_shader_parameter("wave_dir", dir)
	water.set_shader_parameter("wave_speed", Wave.WAVE_SPEED)
	var shell: StandardMaterial3D = materials["shell"]
	shell.emission = accent.lerp(Palette.GOLD, 0.6)


func set_sector(value: int) -> void:
	sector = value
	accent = Palette.accent_for(value)
	_apply_accent()


func set_dir(value: float) -> void:
	dir = value
	_apply_accent()


# ---------------------------------------------------------------- collisions


func has_floor(_distance: float) -> bool:
	# Plus de trous sur la vague : le sol est continu. Les gaps de test
	# restent gérés pour la physique du runner.
	for gap in debug_gaps:
		if _distance >= gap.x and _distance <= gap.y:
			return false
	return true


func check_pickup(hitbox: Dictionary, distance: float, reach: float = 1.0) -> Dictionary:
	# Hauteurs absolues sur la houle mobile.
	var ground := Wave.ground_at(distance, time)
	var bottom: float = ground + float(hitbox["y"])
	var top: float = bottom + float(hitbox["top"])
	for pickup in pickups:
		if bool(pickup["taken"]):
			continue
		var d := float(pickup["d"])
		if absf(d - float(distance)) > reach:
			continue
		var py := Wave.ground_at(d, time) + float(pickup["rel_y"])
		if py < bottom - 0.55 or py > top + 0.6:
			continue
		return pickup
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

	_build_water(root, d0)
	_maybe_decor(root, index, d0)
	_maybe_coins(d0)
	_maybe_pickup(d0)


func _build_water(root: Node3D, d0: float) -> void:
	var center := Vector3(0, 0, -(d0 + L * 0.5) * dir)
	_mesh(assets["surface"], materials["water"], root, center, Vector3.ZERO, false)
	# Ecume le long des deux bords du ruban : le sol est généré par le shader,
	# les lignes restent au ras de l'eau (y ~ 0).
	for side in [-1.0, 1.0]:
		_mesh(assets["foam_edge"], materials["foam"], root,
			center + Vector3(side * (Wave.PLAY_X_MAX - 0.35), 0.05, 0),
			Vector3.ZERO, false)
	_add_floor_range(d0, d0 + L)


## Ruban de jeu : plan horizontal (y = 0 en local), large de PLAY_X, que le
## shader eau déplace verticalement selon Wave.ground_at(d, t). La position
## monde du module applique dir : -d*dir couvre les deux sens de run.
func _build_surface_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xs: Array[float] = [
		Wave.PLAY_X_MIN, -3.5, -1.2, 1.2, 3.5, Wave.PLAY_X_MAX]
	var z_steps := 8
	var span := Wave.PLAY_X_MAX - Wave.PLAY_X_MIN
	for iz in z_steps:
		var z0 := L * 0.5 - float(iz) * L / float(z_steps)
		var z1 := z0 - L / float(z_steps)
		var v0 := (L * 0.5 - z0) / L
		var v1 := (L * 0.5 - z1) / L
		for i in xs.size() - 1:
			var x0: float = xs[i]
			var x1: float = xs[i + 1]
			var u0 := (x0 - Wave.PLAY_X_MIN) / span
			var u1 := (x1 - Wave.PLAY_X_MIN) / span
			_add_face_quad(st,
				Vector3(x0, 0.0, z0),
				Vector3(x1, 0.0, z0),
				Vector3(x0, 0.0, z1),
				Vector3(x1, 0.0, z1),
				Vector2(u0, v0), Vector2(u1, v0),
				Vector2(u0, v1), Vector2(u1, v1))
	st.generate_normals()
	return st.commit()


func _add_face_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_uv(uc)
	st.add_vertex(c)
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_uv(ud)
	st.add_vertex(d)
	st.set_uv(uc)
	st.add_vertex(c)


func _add_floor_range(start_d: float, end_d: float) -> void:
	if not floor_ranges.is_empty():
		var last: Vector2 = floor_ranges[floor_ranges.size() - 1]
		if absf(last.y - start_d) < 0.001:
			last.y = end_d
			floor_ranges[floor_ranges.size() - 1] = last
			return
	floor_ranges.append(Vector2(start_d, end_d))


# ---------------------------------------------------------------- pièces / bonus


## Lignes de pièces "trick" : rasante, arc de saut ou grand saut — de quoi
## récompenser les airs sans jamais bloquer la trajectoire.
func _maybe_coins(d0: float) -> void:
	if d0 < 25.0:
		return
	var roll := rng.randf()
	if roll < 0.34:
		# Ligne rasante : récompense le grind / la vitesse.
		for i in 3:
			_spawn_coin(0.0, 0.85 + rng.randf_range(-0.06, 0.06), d0 + 0.8 + i * 1.9)
	elif roll < 0.62:
		# Arc : sauté propre = pièces.
		_spawn_coin_arc(d0 + 0.5, 7.5, 5, 1.15)
	elif roll < 0.80:
		# Grande arche haute : double saut / figures en l'air.
		_spawn_coin_arc(d0 + 0.5, 11.0, 5, 1.9)
	elif roll < 0.90:
		# Slalom vertical : une pièce haute, une basse, une haute.
		_spawn_coin(0.0, 2.3, d0 + 1.0)
		_spawn_coin(0.0, 0.85, d0 + 3.4)
		_spawn_coin(0.0, 2.3, d0 + 5.8)


func _spawn_coin_arc(start_d: float, span: float, count: int, apex: float) -> void:
	for i in count:
		var t := float(i) / float(maxi(1, count - 1))
		var d := start_d + t * span
		var y := 0.95 + sin(t * PI) * apex
		_spawn_coin(0.0, y, d)


func _spawn_coin(x: float, y: float, d: float) -> void:
	x = 0.0  # plan 2D : les pièces sont toujours dans le plan de jeu
	var node := Node3D.new()
	var base := Wave.ground_at(d, time)
	node.position = Vector3(x, base + y, -d * dir)
	add_child(node)
	var shell := _mesh(assets["shell"], materials["shell"], node, Vector3.ZERO,
		Vector3(0.2, 0, 0.15), false, Vector3(1.15, 0.55, 1.0))
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rim := _mesh(assets["shell_rim"], materials["shell_core"], node, Vector3.ZERO,
		Vector3(PI * 0.5, 0, 0), false, Vector3(1.05, 1.0, 1.05))
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	coins.append({
		"node": node,
		"d": d,
		"x": x,
		"rel_y": y,
		"phase": rng.randf() * TAU,
		"taken": false,
	})


func _maybe_pickup(d0: float) -> void:
	if d0 < 65.0:
		return
	if d0 - last_pickup_d < 30.0:
		return
	var chance := clampf(0.09 + d0 / 5000.0, 0.09, 0.17)
	if rng.randf() > chance:
		return
	var roll := rng.randf()
	var type := "star"
	if roll > 0.90:
		type = "revive"
	elif roll > 0.74:
		type = "boost"
	elif roll > 0.52:
		type = "magnet"
	elif roll > 0.30:
		type = "shield"
	var d := d0 + L * 0.5 + rng.randf_range(-1.2, 1.2)
	_spawn_pickup(type, d)
	last_pickup_d = d


func _spawn_pickup(type: String, d: float) -> void:
	var x := 0.0
	var node := Node3D.new()
	var base := Wave.ground_at(d, time)
	var rel_y := rng.randf_range(0.95, 1.65)
	node.position = Vector3(x, base + rel_y, -d * dir)
	add_child(node)
	var material_key := "pickup_" + type
	var halo_color := Palette.GOLD
	match type:
		"boost":
			_mesh(assets["pickup_ring"], materials["pickup_ring"], node, Vector3.ZERO,
				Vector3(PI * 0.5, 0, 0), false, Vector3(1.15, 1.15, 1.0))
			_mesh(assets["pickup_star"], materials[material_key], node, Vector3.ZERO,
				Vector3.ZERO, false, Vector3(0.9, 0.9, 0.9))
			halo_color = Palette.GOLD
		"magnet":
			_mesh(assets["pickup_star"], materials[material_key], node, Vector3.ZERO,
				Vector3(0, 0, PI * 0.5), false, Vector3(1.0, 0.8, 1.0))
			halo_color = Palette.MAGENTA
		"shield":
			_mesh(assets["pickup_star"], materials[material_key], node, Vector3.ZERO,
				Vector3.ZERO, false, Vector3(1.15, 1.15, 1.15))
			halo_color = Palette.LILAC
		"revive":
			_mesh(assets["pickup_star"], materials[material_key], node, Vector3.ZERO,
				Vector3.ZERO, false, Vector3(1.45, 1.45, 1.45))
			halo_color = Palette.ORANGE
		_:
			_mesh(assets["shell"], materials["shell"], node, Vector3.ZERO,
				Vector3(0.2, 0, 0.15), false, Vector3(1.3, 0.8, 1.1))
			halo_color = Palette.GOLD
	_halo(node, Vector3.ZERO, 1.5, halo_color, 0.4, 2.0)
	pickups.append({
		"node": node,
		"d": d,
		"x": x,
		"rel_y": rel_y,
		"type": type,
		"phase": rng.randf() * TAU,
		"taken": false,
	})


# ---------------------------------------------------------------- décor


func _maybe_decor(root: Node3D, index: int, d0: float) -> void:
	# Îlots au large (toujours du même côté, perpendiculaire au run).
	if index % 9 == 3:
		var islet := Node3D.new()
		var at := Vector3(-rng.randf_range(9.0, 15.0), -2.4, -(d0 + 2.0) * dir)
		islet.position = at
		add_child(islet)
		_mesh(assets["islet"], materials["island"], islet,
			Vector3(0, -0.2, 0), Vector3(0, rng.randf() * TAU, 0), false,
			Vector3(rng.randf_range(1.2, 2.0), rng.randf_range(0.6, 1.1), rng.randf_range(1.2, 2.0)))
		if rng.randf() < 0.75:
			_build_palm(islet, Vector3(0, 0.5, 0), rng.randf_range(2.8, 4.4))
		decor_anim.append({
			"node": islet,
			"base_y": at.y,
			"phase": rng.randf() * TAU,
			"speed": rng.randf_range(0.45, 0.8),
			"amp": rng.randf_range(0.08, 0.22),
			"spin": rng.randf_range(-0.05, 0.05),
		})

	# Boussoles au large.
	if index % 7 == 2:
		var buoy := Node3D.new()
		var at := Vector3(-6.0, Wave.ground_at(d0 + 2.0, time) + 0.3,
			-(d0 + rng.randf_range(1.0, 4.0)) * dir)
		buoy.position = at
		add_child(buoy)
		_mesh(assets["buoy"], materials["buoy"], buoy, Vector3.ZERO, Vector3.ZERO, false)
		_mesh(assets["buoy_band"], materials["buoy_band"], buoy,
			Vector3(0, 0.02, 0), Vector3(0, 0.3, 0), false, Vector3(1.0, 1.0, 1.0))
		decor_anim.append({
			"node": buoy,
			"base_y": at.y,
			"phase": rng.randf() * TAU,
			"speed": rng.randf_range(0.7, 1.2),
			"amp": rng.randf_range(0.08, 0.16),
			"spin": rng.randf_range(-0.1, 0.1),
		})

	# Méduse décorative dérivant sur la houle (aucune collision).
	if index % 11 == 5 and rng.randf() < 0.6:
		var jelly := Node3D.new()
		var jd := d0 + rng.randf_range(0.5, L - 0.5)
		var jy := Wave.ground_at(jd, time) + rng.randf_range(1.8, 2.9)
		var at := Vector3(rng.randf_range(-4.5, 4.5), jy, -jd * dir)
		jelly.position = at
		add_child(jelly)
		var bell := _mesh(assets["jelly"], materials["jelly"], jelly, Vector3.ZERO,
			Vector3.ZERO, false, Vector3(0.8, 0.6, 0.8))
		bell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in 4:
			var tentacle := _mesh(assets["jelly_tentacle"], materials["jelly_glow"], jelly,
				Vector3(0, -0.45, 0), Vector3.ZERO, false, Vector3(0.8, 0.8, 0.8))
			tentacle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		decor_anim.append({
			"node": jelly,
			"base_y": at.y,
			"phase": rng.randf() * TAU,
			"speed": rng.randf_range(0.9, 1.4),
			"amp": rng.randf_range(0.15, 0.3),
			"spin": rng.randf_range(-0.25, 0.25),
		})


func _build_palm(parent: Node3D, at: Vector3, height: float) -> void:
	var trunk := _mesh(assets["palm_trunk"], materials["palm_trunk"], parent,
		at + Vector3(0, height * 0.5, 0), Vector3(0, 0, 0.08), false,
		Vector3(1.0, height / 3.4, 1.0))
	trunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 6:
		var angle := TAU * float(i) / 6.0
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		_mesh(assets["palm_leaf"], materials["palm"], parent,
			at + Vector3(0, height, 0) + direction * 0.72,
			Vector3(0.28, -angle, 0.0), false)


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
	for i in range(coins.size() - 1, -1, -1):
		var coin: Dictionary = coins[i]
		if bool(coin["taken"]) or float(coin["d"]) < distance - 12.0:
			var node: Node3D = coin["node"]
			if is_instance_valid(node):
				node.queue_free()
			coins.remove_at(i)
	for i in range(pickups.size() - 1, -1, -1):
		var pickup: Dictionary = pickups[i]
		if bool(pickup["taken"]) or float(pickup["d"]) < distance - 12.0:
			var node: Node3D = pickup["node"]
			if is_instance_valid(node):
				node.queue_free()
			pickups.remove_at(i)
	for i in range(floor_ranges.size() - 1, -1, -1):
		if floor_ranges[i].y < distance - 60.0:
			floor_ranges.remove_at(i)
	for i in range(decor_anim.size() - 1, -1, -1):
		if not is_instance_valid(decor_anim[i]["node"]):
			decor_anim.remove_at(i)


# ---------------------------------------------------------------- helpers de test


func debug_spawn_coin(x: float, y: float, d: float) -> void:
	_spawn_coin(x, y, d)


func debug_spawn_pickup(type: String, d: float) -> void:
	_spawn_pickup(type, d)


func debug_force_gap(from_d: float, to_d: float) -> void:
	debug_gaps.append(Vector2(from_d, to_d))


func debug_clear_debug_gaps() -> void:
	debug_gaps.clear()
