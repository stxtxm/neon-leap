extends Node3D
## Environnement du monde : ciel synthwave, lumière, grille d'abîme,
## montagnes lointaines, anneaux et poussière lumineuse.

const Palette = preload("res://scripts/palette.gd")
const SKY_SHADER = preload("res://shaders/sky.gdshader")
const GRID_SHADER = preload("res://shaders/grid.gdshader")

var env: WorldEnvironment
var sky_material: ShaderMaterial
var abyss: MeshInstance3D
var abyss_material: ShaderMaterial
var mountains: Node3D
var particles: CPUParticles3D
var particle_material: ShaderMaterial
var rings: Array[MeshInstance3D] = []
var ring_materials: Array[StandardMaterial3D] = []
var accent := Palette.CYAN
var time := 0.0


func _ready() -> void:
	_build_environment()
	_build_lights()
	_build_abyss()
	_build_mountains()
	_build_particles()


func _process(delta: float) -> void:
	time += delta
	for ring in rings:
		if is_instance_valid(ring):
			ring.rotation.z += delta * 0.04
			ring.rotation.y += delta * 0.015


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
	environment.tonemap_exposure = 1.12
	environment.fog_enabled = true
	environment.fog_light_color = Color("#2a1250")
	environment.fog_light_energy = 0.55
	environment.fog_density = 0.008
	environment.fog_sky_affect = 0.22
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.12
	environment.adjustment_contrast = 1.04
	env = WorldEnvironment.new()
	env.environment = environment
	add_child(env)


func _build_lights() -> void:
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, -32, 0)
	key.light_color = Color("#ffb6e8")
	key.light_energy = 1.25
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 55.0
	key.shadow_bias = 0.04
	key.shadow_normal_bias = 0.8
	add_child(key)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-24, 140, 0)
	fill.light_color = Color("#6fd8ff")
	fill.light_energy = 0.45
	fill.shadow_enabled = false
	add_child(fill)


func _build_abyss() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(360, 360)
	abyss_material = ShaderMaterial.new()
	abyss_material.shader = GRID_SHADER
	abyss_material.set_shader_parameter("line_color", accent)
	abyss_material.set_shader_parameter("strength", 0.24)
	abyss_material.set_shader_parameter("use_lanes", false)
	abyss_material.set_shader_parameter("use_grid", true)
	abyss_material.set_shader_parameter("grid_count", 64.0)
	abyss_material.set_shader_parameter("line_width", 0.006)
	abyss_material.set_shader_parameter("rows", 64.0)
	abyss_material.set_shader_parameter("scroll_speed", 0.05)
	abyss_material.set_shader_parameter("fade_near", 20.0)
	abyss_material.set_shader_parameter("fade_far", 300.0)
	abyss = MeshInstance3D.new()
	abyss.mesh = plane
	abyss.material_override = abyss_material
	abyss.position = Vector3(0, -17.0, -90.0)
	abyss.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(abyss)


func _build_mountains() -> void:
	mountains = Node3D.new()
	add_child(mountains)
	var random := RandomNumberGenerator.new()
	random.seed = 98241
	var rock_mat := Palette.standard(Color("#120a24"), Color("#1a0e36"), 0.05, 0.05, 0.9)
	rock_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in 22:
		var height := random.randf_range(28.0, 85.0)
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = random.randf_range(16.0, 42.0)
		cone.height = height
		cone.radial_segments = 5
		cone.rings = 1
		var peak := MeshInstance3D.new()
		peak.mesh = cone
		peak.material_override = rock_mat
		peak.position = Vector3(
			random.randf_range(-150.0, 150.0),
			height * 0.5 - 30.0,
			random.randf_range(-235.0, -150.0)
		)
		peak.rotation.y = random.randf() * TAU
		peak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mountains.add_child(peak)

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 24.0
	ring_mesh.outer_radius = 24.55
	ring_mesh.rings = 64
	ring_mesh.ring_segments = 5
	for i in 3:
		var mat := Palette.neon(Palette.LILAC, 1.5)
		var ring := MeshInstance3D.new()
		ring.mesh = ring_mesh
		ring.material_override = mat
		ring.position = Vector3(
			-60.0 + i * 60.0 + random.randf_range(-18.0, 18.0),
			42.0 + random.randf_range(-12.0, 18.0),
			-190.0 - i * 14.0
		)
		ring.rotation.x = PI * 0.5
		ring.rotation.y = random.randf_range(-0.3, 0.3)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mountains.add_child(ring)
		rings.append(ring)
		ring_materials.append(mat)


func _build_particles() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.13, 0.13)
	particle_material = ShaderMaterial.new()
	particle_material.shader = Palette.GLOW_SHADER
	particle_material.set_shader_parameter("tint", accent)
	particle_material.set_shader_parameter("strength", 0.85)
	particle_material.set_shader_parameter("power", 1.7)
	particles = CPUParticles3D.new()
	particles.amount = 64
	particles.lifetime = 8.0
	particles.preprocess = 8.0
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(22.0, 5.0, 30.0)
	particles.direction = Vector3(0, 1, 0)
	particles.spread = 40.0
	particles.gravity = Vector3(0, 0.03, 0)
	particles.initial_velocity_min = 0.05
	particles.initial_velocity_max = 0.4
	particles.scale_amount_min = 0.5
	particles.scale_amount_max = 1.6
	particles.color = accent
	particles.mesh = quad
	particles.material_override = particle_material
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.position = Vector3(0, 2.4, -25)
	add_child(particles)


func update_focus(player_z: float) -> void:
	if abyss != null:
		abyss.position.z = player_z - 75.0
	if mountains != null:
		mountains.position.z = player_z
	if particles != null:
		particles.position.z = player_z - 25.0


func set_accent(color: Color) -> void:
	accent = color
	if sky_material != null:
		sky_material.set_shader_parameter("aurora_color", color)
	if abyss_material != null:
		abyss_material.set_shader_parameter("line_color", color)
	if particle_material != null:
		particle_material.set_shader_parameter("tint", color)
	if particles != null:
		particles.color = color
	for mat in ring_materials:
		mat.albedo_color = color
		mat.emission = color
