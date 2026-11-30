extends Node3D
## Environnement de Shorebreak Surfers : océan au couchant, vague qui se referme,
## écume, îles lointaines, nuages et mouettes.

const Palette = preload("res://scripts/palette.gd")
const SKY_SHADER = preload("res://shaders/sky.gdshader")
const WATER_SHADER = preload("res://shaders/water.gdshader")
const WAVE_SHADER = preload("res://shaders/wave.gdshader")
const FOAM_SHADER = preload("res://shaders/foam.gdshader")

const WALL_PROFILE := [
	Vector2(6.8, -1.2),
	Vector2(7.6, 0.9),
	Vector2(8.4, 3.1),
	Vector2(8.5, 5.3),
	Vector2(7.3, 7.2),
	Vector2(4.8, 8.3),
	Vector2(1.8, 8.8),
	Vector2(-1.2, 8.9),
]

var env: WorldEnvironment
var sky_material: ShaderMaterial
var ocean: MeshInstance3D
var ocean_material: ShaderMaterial
var wall_root: Node3D
var wall_material: ShaderMaterial
var crest_material: StandardMaterial3D
var islands_root: Node3D
var clouds_root: Node3D
var gulls_root: Node3D
var horizon_foam: MeshInstance3D
var mist: CPUParticles3D
var mist_material: ShaderMaterial
var crest_spray: CPUParticles3D
var crest_material_particles: ShaderMaterial
var lighthouse_glow: ShaderMaterial
var accent := Palette.CYAN
var time := 0.0
var gulls: Array[Dictionary] = []
var clouds: Array[Dictionary] = []


func _ready() -> void:
	_build_environment()
	_build_lights()
	_build_ocean()
	_build_wave()
	_build_islands()
	_build_clouds()
	_build_gulls()
	_build_particles()
	_build_horizon_foam()


func _process(delta: float) -> void:
	time += delta

	for gull in gulls:
		var node: Node3D = gull["node"]
		if not is_instance_valid(node):
			continue
		var base: Vector3 = gull["base"]
		var phase := float(gull["phase"])
		node.position.x = base.x + sin(time * 0.24 + phase) * 8.0
		node.position.z = base.z + cos(time * 0.18 + phase) * 4.0
		node.position.y = base.y + sin(time * 0.65 + phase) * 0.8
		var flap := sin(time * 4.2 + phase) * 0.55
		(gull["left"] as Node3D).rotation.z = flap
		(gull["right"] as Node3D).rotation.z = -flap

	for cloud in clouds:
		var node: Node3D = cloud["node"]
		if is_instance_valid(node):
			node.position.x = float(cloud["base_x"]) + sin(time * float(cloud["speed"]) + float(cloud["phase"])) * 4.0

	if lighthouse_glow != null:
		lighthouse_glow.set_shader_parameter("strength", 0.45 + 0.15 * sin(time * 2.1))


func _build_environment() -> void:
	var environment := Environment.new()
	sky_material = ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.9
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.15
	environment.fog_enabled = true
	environment.fog_light_color = Color("#ff9e7a")
	environment.fog_light_energy = 0.5
	environment.fog_density = 0.0045
	environment.fog_sky_affect = 0.2
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.08
	environment.adjustment_contrast = 1.03
	env = WorldEnvironment.new()
	env.environment = environment
	add_child(env)


func _build_lights() -> void:
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, -20, 0)
	key.light_color = Color("#ffd0a8")
	key.light_energy = 1.3
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 60.0
	key.shadow_bias = 0.04
	key.shadow_normal_bias = 0.8
	add_child(key)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, 150, 0)
	fill.light_color = Color("#5fe6e0")
	fill.light_energy = 0.55
	fill.shadow_enabled = false
	add_child(fill)


func _build_ocean() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(700, 700)
	plane.subdivide_width = 20
	plane.subdivide_depth = 20
	ocean_material = ShaderMaterial.new()
	ocean_material.shader = WATER_SHADER
	ocean_material.set_shader_parameter("deep_color", Color("#052b38"))
	ocean_material.set_shader_parameter("shallow_color", Color("#0c6572"))
	ocean_material.set_shader_parameter("foam_color", Palette.FOAM)
	ocean_material.set_shader_parameter("sun_color", Color("#ffd9a0"))
	ocean_material.set_shader_parameter("accent_color", accent)
	ocean_material.set_shader_parameter("flow_speed", 0.35)
	ocean_material.set_shader_parameter("foam_amount", 0.16)
	ocean_material.set_shader_parameter("wave_strength", 0.16)
	ocean_material.set_shader_parameter("use_edges", false)
	ocean = MeshInstance3D.new()
	ocean.name = "Ocean"
	ocean.mesh = plane
	ocean.material_override = ocean_material
	ocean.position = Vector3(0, -2.6, -170)
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ocean)


func _build_wave() -> void:
	wall_root = Node3D.new()
	wall_root.name = "Wave"
	add_child(wall_root)

	wall_material = ShaderMaterial.new()
	wall_material.shader = WAVE_SHADER
	wall_material.set_shader_parameter("deep_color", Color("#04212e"))
	wall_material.set_shader_parameter("mid_color", Color("#0a6570"))
	wall_material.set_shader_parameter("crest_color", Color("#2fd8c8"))
	wall_material.set_shader_parameter("foam_color", Palette.FOAM)
	wall_material.set_shader_parameter("rim_color", accent)
	wall_material.set_shader_parameter("sun_color", Color("#ffd9a0"))
	wall_material.set_shader_parameter("foam_amount", 0.7)
	wall_material.set_shader_parameter("flow_speed", 0.45)

	var wall := MeshInstance3D.new()
	wall.name = "WaveWall"
	wall.mesh = _make_wave_mesh()
	wall.material_override = wall_material
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wall_root.add_child(wall)

	crest_material = StandardMaterial3D.new()
	crest_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crest_material.albedo_color = Color(0.9, 1.0, 1.0, 0.9)
	crest_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	crest_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	crest_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	crest_material.emission_enabled = true
	crest_material.emission = Palette.FOAM
	crest_material.emission_energy_multiplier = 1.4
	crest_material.disable_receive_shadows = true

	var crest := MeshInstance3D.new()
	crest.name = "Crest"
	crest.mesh = _make_crest_mesh()
	crest.material_override = crest_material
	crest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wall_root.add_child(crest)


func _make_wave_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z_start := 40.0
	var z_end := -250.0
	var step := 6.0
	var z_steps := int((z_start - z_end) / step)
	var profile_count := WALL_PROFILE.size()
	for iz in z_steps:
		var z0 := z_start - float(iz) * step
		var z1 := z0 - step
		for i in profile_count - 1:
			var p0: Vector2 = WALL_PROFILE[i]
			var p1: Vector2 = WALL_PROFILE[i + 1]
			var u0 := float(i) / float(profile_count - 1)
			var u1 := float(i + 1) / float(profile_count - 1)
			var v0 := (z_start - z0) / 8.0
			var v1 := (z_start - z1) / 8.0
			var a := Vector3(p0.x, p0.y, z0)
			var b := Vector3(p1.x, p1.y, z0)
			var c := Vector3(p0.x, p0.y, z1)
			var d := Vector3(p1.x, p1.y, z1)
			_add_quad(st, a, b, c, d,
				Vector2(u0, v0), Vector2(u1, v0),
				Vector2(u0, v1), Vector2(u1, v1))
	return st.commit()


func _make_crest_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crest_point: Vector2 = WALL_PROFILE[WALL_PROFILE.size() - 1]
	var z_start := 40.0
	var z_end := -250.0
	var step := 6.0
	var z_steps := int((z_start - z_end) / step)
	for iz in z_steps:
		var z0 := z_start - float(iz) * step
		var z1 := z0 - step
		var y0 := crest_point.y + 0.16 + sin(z0 * 0.08) * 0.22
		var y1 := crest_point.y + 0.16 + sin(z1 * 0.08) * 0.22
		var a := Vector3(crest_point.x - 0.55, y0, z0)
		var b := Vector3(crest_point.x + 0.55, y0, z0)
		var c := Vector3(crest_point.x - 0.55, y1, z1)
		var d := Vector3(crest_point.x + 0.55, y1, z1)
		_add_quad(st, a, b, c, d,
			Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1))
	return st.commit()


func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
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


func _build_islands() -> void:
	islands_root = Node3D.new()
	islands_root.name = "Islands"
	add_child(islands_root)

	var rock := Palette.standard(Color("#082630"), Color("#0b3a44"), 0.12, 0.0, 0.9)
	rock.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var configs := [
		Vector3(-150, -2, -20),
		Vector3(-72, -2, -40),
		Vector3(95, -2, -30),
		Vector3(170, -2, -10),
	]
	for at in configs:
		var island := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.4
		cone.bottom_radius = 12.0
		cone.height = 26.0
		cone.radial_segments = 6
		cone.rings = 1
		island.mesh = cone
		island.material_override = rock
		island.position = at
		island.scale = Vector3(1.0, 0.7, 0.8)
		island.rotation.y = at.x * 0.01
		island.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		islands_root.add_child(island)

	# Phare chaud sur l'île de droite.
	var tower_mat := Palette.standard(Color("#f4e7d2"), Color("#ffb37a"), 0.15, 0.05, 0.6)
	var band_mat := Palette.standard(Color("#ff6b6b"), Color("#ff6b6b"), 0.4, 0.05, 0.5)
	var lamp_mat := Palette.neon(Palette.GOLD, 3.0)
	var base := Vector3(95, 6.0, -30)
	for i in 4:
		var band := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 1.25
		cylinder.bottom_radius = 1.55
		cylinder.height = 4.2
		cylinder.radial_segments = 8
		band.mesh = cylinder
		band.material_override = tower_mat if i % 2 == 0 else band_mat
		band.position = base + Vector3(0, i * 4.2, 0)
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		islands_root.add_child(band)
	var lamp := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.5
	sphere.height = 3.0
	lamp.mesh = sphere
	lamp.material_override = lamp_mat
	lamp.position = base + Vector3(0, 17.2, 0)
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	islands_root.add_child(lamp)

	lighthouse_glow = ShaderMaterial.new()
	lighthouse_glow.shader = Palette.GLOW_SHADER
	lighthouse_glow.set_shader_parameter("tint", Palette.GOLD)
	lighthouse_glow.set_shader_parameter("strength", 0.5)
	lighthouse_glow.set_shader_parameter("power", 1.8)
	var halo := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(16, 16)
	halo.mesh = quad
	halo.material_override = lighthouse_glow
	halo.position = base + Vector3(0, 17.2, 0)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	islands_root.add_child(halo)


func _build_clouds() -> void:
	clouds_root = Node3D.new()
	clouds_root.name = "Clouds"
	add_child(clouds_root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77123
	for i in 7:
		var quad := QuadMesh.new()
		quad.size = Vector2(rng.randf_range(24.0, 46.0), rng.randf_range(5.0, 10.0))
		var cloud := MeshInstance3D.new()
		cloud.mesh = quad
		cloud.material_override = Palette.glow_material(
			Color(1.0, 0.56, 0.42, 0.30), 0.32, 2.0)
		cloud.position = Vector3(
			rng.randf_range(-120.0, 120.0),
			rng.randf_range(16.0, 32.0),
			rng.randf_range(-260.0, -160.0))
		cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		clouds_root.add_child(cloud)
		clouds.append({
			"node": cloud,
			"base_x": cloud.position.x,
			"speed": rng.randf_range(0.02, 0.06),
			"phase": rng.randf() * TAU,
		})


func _build_gulls() -> void:
	gulls_root = Node3D.new()
	gulls_root.name = "Gulls"
	add_child(gulls_root)
	var bird_mat := Palette.standard(Color("#f8f4ea"), Color("#ffd0a8"), 0.25, 0.0, 0.8)
	var beak_mat := Palette.standard(Color("#ffb15c"), Color("#ffb15c"), 0.2, 0.0, 0.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4211
	for i in 4:
		var gull := Node3D.new()
		var body := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.09
		capsule.height = 0.55
		capsule.radial_segments = 6
		capsule.rings = 2
		body.mesh = capsule
		body.material_override = bird_mat
		body.rotation.x = PI * 0.5
		gull.add_child(body)

		var beak := MeshInstance3D.new()
		var beak_mesh := BoxMesh.new()
		beak_mesh.size = Vector3(0.06, 0.05, 0.18)
		beak.mesh = beak_mesh
		beak.material_override = beak_mat
		beak.position = Vector3(0, 0.02, -0.34)
		gull.add_child(beak)

		var left_pivot := Node3D.new()
		left_pivot.position = Vector3(-0.05, 0, 0)
		gull.add_child(left_pivot)
		var right_pivot := Node3D.new()
		right_pivot.position = Vector3(0.05, 0, 0)
		gull.add_child(right_pivot)
		for side in [-1.0, 1.0]:
			var pivot := left_pivot if side < 0.0 else right_pivot
			var wing := MeshInstance3D.new()
			var wing_mesh := BoxMesh.new()
			wing_mesh.size = Vector3(1.05, 0.02, 0.26)
			wing.mesh = wing_mesh
			wing.material_override = bird_mat
			wing.position = Vector3(side * 0.52, 0, 0.02)
			pivot.add_child(wing)

		var base := Vector3(
			rng.randf_range(-26.0, 26.0),
			rng.randf_range(8.0, 16.0),
			rng.randf_range(-95.0, -35.0))
		gull.position = base
		gull.rotation.y = rng.randf_range(-0.4, 0.4)
		gull.scale = Vector3.ONE * rng.randf_range(0.8, 1.2)
		gulls_root.add_child(gull)
		gulls.append({
			"node": gull,
			"left": left_pivot,
			"right": right_pivot,
			"base": base,
			"phase": rng.randf() * TAU,
		})


func _build_particles() -> void:
	var mist_quad := QuadMesh.new()
	mist_quad.size = Vector2(0.14, 0.14)
	mist_material = ShaderMaterial.new()
	mist_material.shader = Palette.GLOW_SHADER
	mist_material.set_shader_parameter("tint", Palette.FOAM)
	mist_material.set_shader_parameter("strength", 0.32)
	mist_material.set_shader_parameter("power", 2.1)
	mist = CPUParticles3D.new()
	mist.amount = 52
	mist.lifetime = 6.0
	mist.preprocess = 6.0
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(11.0, 1.6, 18.0)
	mist.direction = Vector3(0, 1, 0)
	mist.spread = 35.0
	mist.gravity = Vector3(0, 0.02, 0)
	mist.initial_velocity_min = 0.1
	mist.initial_velocity_max = 0.5
	mist.scale_amount_min = 0.6
	mist.scale_amount_max = 1.8
	mist.color = Palette.FOAM
	mist.mesh = mist_quad
	mist.material_override = mist_material
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mist.position = Vector3(0, 1.4, -20)
	add_child(mist)

	var spray_quad := QuadMesh.new()
	spray_quad.size = Vector2(0.16, 0.16)
	crest_material_particles = ShaderMaterial.new()
	crest_material_particles.shader = Palette.GLOW_SHADER
	crest_material_particles.set_shader_parameter("tint", Palette.FOAM)
	crest_material_particles.set_shader_parameter("strength", 0.4)
	crest_material_particles.set_shader_parameter("power", 2.2)
	crest_spray = CPUParticles3D.new()
	crest_spray.amount = 36
	crest_spray.lifetime = 3.2
	crest_spray.preprocess = 3.2
	crest_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	crest_spray.emission_box_extents = Vector3(3.0, 0.5, 18.0)
	crest_spray.direction = Vector3(0, 0.6, 0.2)
	crest_spray.spread = 65.0
	crest_spray.gravity = Vector3(0, -1.2, 0)
	crest_spray.initial_velocity_min = 0.5
	crest_spray.initial_velocity_max = 1.6
	crest_spray.scale_amount_min = 0.6
	crest_spray.scale_amount_max = 1.4
	crest_spray.color = Palette.FOAM
	crest_spray.mesh = spray_quad
	crest_spray.material_override = crest_material_particles
	crest_spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crest_spray.position = Vector3(3.6, 8.0, -24)
	add_child(crest_spray)


func _build_horizon_foam() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(460, 1.6)
	horizon_foam = MeshInstance3D.new()
	horizon_foam.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = FOAM_SHADER
	mat.set_shader_parameter("foam_color", Palette.FOAM)
	mat.set_shader_parameter("strength", 0.45)
	mat.set_shader_parameter("flow", 0.6)
	mat.set_shader_parameter("dashes", 0.0)
	horizon_foam.material_override = mat
	horizon_foam.position = Vector3(0, -2.15, -236)
	horizon_foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(horizon_foam)


func update_focus(player_z: float) -> void:
	if ocean != null:
		ocean.position.z = player_z - 170.0
	if wall_root != null:
		wall_root.position.z = player_z
	if islands_root != null:
		islands_root.position.z = player_z - 250.0
	if clouds_root != null:
		clouds_root.position.z = player_z - 200.0
	if gulls_root != null:
		gulls_root.position.z = player_z - 70.0
	if mist != null:
		mist.position.z = player_z - 20.0
	if crest_spray != null:
		crest_spray.position.z = player_z - 24.0
	if horizon_foam != null:
		horizon_foam.position.z = player_z - 236.0


func set_accent(color: Color) -> void:
	accent = color
	if sky_material != null:
		sky_material.set_shader_parameter("accent_color", color)
	if ocean_material != null:
		ocean_material.set_shader_parameter("accent_color", color)
	if wall_material != null:
		wall_material.set_shader_parameter("rim_color", color.lerp(Palette.FOAM, 0.35))
	if mist_material != null:
		mist_material.set_shader_parameter("tint", color.lerp(Palette.FOAM, 0.55))
	if crest_material_particles != null:
		crest_material_particles.set_shader_parameter("tint", color.lerp(Palette.FOAM, 0.45))
	if crest_material != null:
		crest_material.emission = color.lerp(Palette.FOAM, 0.6)
	if lighthouse_glow != null:
		lighthouse_glow.set_shader_parameter("tint", color.lerp(Palette.GOLD, 0.5))
