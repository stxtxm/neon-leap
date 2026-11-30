extends Node3D
## Nova — le coureur. Mesh procédural, animation de course, saut/double saut,
## glissade, hitbox et traînée de ruban néon.

signal jumped(kind: int)
signal landed(force: float, dive: bool)
signal died(kind: String)

const Palette = preload("res://scripts/palette.gd")
const SHADOW_SHADER = preload("res://shaders/shadow.gdshader")

const LANES := [-2.35, 0.0, 2.35]
const HALF_WIDTH := 0.36
const HEIGHT := 1.28
const SLIDE_HEIGHT := 0.6
const JUMP_VELOCITY := 10.6
const DOUBLE_VELOCITY := 9.4
const GRAVITY := 32.0
const LANE_SPEED := 13.0
const COYOTE_TIME := 0.1
const JUMP_BUFFER := 0.12

var lane := 1
var x := 0.0
var y := 0.0
var vy := 0.0
var grounded := true
var jumps_used := 0
var sliding := false
var slide_time := 0.0
var dive := false
var alive := true
var coyote := COYOTE_TIME
var jump_buffer := 0.0
var rush := false
var speed_ref := 0.0

var visual: Node3D
var pivot: Node3D
var leg_left: Node3D
var leg_right: Node3D
var arm_left: Node3D
var arm_right: Node3D
var aura: MeshInstance3D
var aura_material: ShaderMaterial
var shadow: MeshInstance3D
var light: OmniLight3D
var trail_node: MeshInstance3D
var trail_mesh: ImmediateMesh
var trail_material: StandardMaterial3D
var trail_points: Array[Dictionary] = []

var accent := Palette.CYAN
var suit_mat: StandardMaterial3D
var dark_mat: StandardMaterial3D
var accent_mat: StandardMaterial3D
var glow_mat: StandardMaterial3D
var visor_mat: StandardMaterial3D

var run_phase := 0.0
var idle_phase := 0.0
var stretch := 0.0
var spin_time := 0.0
var death_time := 0.0
var trail_rush := false


func _ready() -> void:
	_build_body()
	_build_trail()
	_build_aura()
	_build_shadow()
	_build_light()
	_apply_accent(accent)


func _build_body() -> void:
	visual = Node3D.new()
	add_child(visual)

	pivot = Node3D.new()
	pivot.position = Vector3(0, 0.72, 0)
	visual.add_child(pivot)

	suit_mat = Palette.standard(Color("#eef2ff"), Color("#7fe9ff"), 0.18, 0.45, 0.26)
	dark_mat = Palette.standard(Color("#191833"), Color("#4a3dff"), 0.08, 0.7, 0.28)
	accent_mat = Palette.neon(accent, 2.8)
	glow_mat = Palette.standard(accent, accent, 4.5, 0.1, 0.2)
	visor_mat = Palette.standard(Color("#07060f"), Color("#000000"), 0.0, 0.85, 0.1)

	var torso := _mesh(CapsuleMesh.new(), suit_mat, pivot)
	(torso.mesh as CapsuleMesh).radius = 0.23
	(torso.mesh as CapsuleMesh).height = 0.64
	torso.position = Vector3(0, 0.02, 0)

	var chest := _mesh(BoxMesh.new(), dark_mat, pivot)
	(chest.mesh as BoxMesh).size = Vector3(0.34, 0.22, 0.24)
	chest.position = Vector3(0, 0.14, -0.04)

	var core := _mesh(SphereMesh.new(), glow_mat, pivot)
	(core.mesh as SphereMesh).radius = 0.075
	(core.mesh as SphereMesh).height = 0.15
	(core.mesh as SphereMesh).radial_segments = 8
	(core.mesh as SphereMesh).rings = 4
	core.position = Vector3(0, 0.14, -0.19)
	_add_halo(pivot, Vector3(0, 0.14, -0.2), 0.55, accent, 0.8)

	var head := _mesh(SphereMesh.new(), suit_mat, pivot)
	(head.mesh as SphereMesh).radius = 0.205
	(head.mesh as SphereMesh).height = 0.41
	(head.mesh as SphereMesh).radial_segments = 12
	(head.mesh as SphereMesh).rings = 6
	head.position = Vector3(0, 0.47, 0)

	var fin := _mesh(BoxMesh.new(), accent_mat, pivot)
	(fin.mesh as BoxMesh).size = Vector3(0.055, 0.17, 0.24)
	fin.position = Vector3(0, 0.64, 0.02)
	fin.rotation.x = -0.15

	var visor := _mesh(BoxMesh.new(), visor_mat, pivot)
	(visor.mesh as BoxMesh).size = Vector3(0.3, 0.115, 0.12)
	visor.position = Vector3(0, 0.49, -0.15)
	visor.rotation.x = 0.06

	var eye := _mesh(BoxMesh.new(), glow_mat, pivot)
	(eye.mesh as BoxMesh).size = Vector3(0.26, 0.038, 0.02)
	eye.position = Vector3(0, 0.49, -0.215)

	for side in [-1.0, 1.0]:
		var ear := _mesh(CylinderMesh.new(), accent_mat, pivot)
		var ear_mesh := ear.mesh as CylinderMesh
		ear_mesh.top_radius = 0.0
		ear_mesh.bottom_radius = 0.065
		ear_mesh.height = 0.24
		ear_mesh.radial_segments = 4
		ear.position = Vector3(0.13 * side, 0.67, 0.01)
		ear.rotation.z = -0.32 * side
		ear.rotation.y = PI * 0.25

		var pad := _mesh(SphereMesh.new(), accent_mat, pivot)
		(pad.mesh as SphereMesh).radius = 0.095
		(pad.mesh as SphereMesh).height = 0.19
		(pad.mesh as SphereMesh).radial_segments = 8
		(pad.mesh as SphereMesh).rings = 4
		pad.position = Vector3(0.275 * side, 0.2, 0)
		pad.scale = Vector3(1.0, 0.75, 0.9)

	var collar := _mesh(TorusMesh.new(), dark_mat, pivot)
	(collar.mesh as TorusMesh).inner_radius = 0.16
	(collar.mesh as TorusMesh).outer_radius = 0.23
	(collar.mesh as TorusMesh).rings = 12
	(collar.mesh as TorusMesh).ring_segments = 6
	collar.position = Vector3(0, 0.27, 0.02)
	collar.scale = Vector3(1.0, 1.0, 0.75)

	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(0.29 * side, 0.22, 0)
		pivot.add_child(arm)
		var limb := _mesh(CapsuleMesh.new(), dark_mat, arm)
		(limb.mesh as CapsuleMesh).radius = 0.058
		(limb.mesh as CapsuleMesh).height = 0.36
		limb.position = Vector3(0, -0.16, 0)
		var band := _mesh(BoxMesh.new(), accent_mat, arm)
		(band.mesh as BoxMesh).size = Vector3(0.12, 0.045, 0.12)
		band.position = Vector3(0, -0.3, 0)
		if side < 0.0:
			arm_left = arm
		else:
			arm_right = arm

	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(0.115 * side, -0.24, 0)
		pivot.add_child(leg)
		var limb := _mesh(CapsuleMesh.new(), suit_mat, leg)
		(limb.mesh as CapsuleMesh).radius = 0.072
		(limb.mesh as CapsuleMesh).height = 0.38
		limb.position = Vector3(0, -0.17, 0)
		var foot := _mesh(BoxMesh.new(), dark_mat, leg)
		(foot.mesh as BoxMesh).size = Vector3(0.14, 0.09, 0.26)
		foot.position = Vector3(0, -0.35, -0.05)
		var knee := _mesh(BoxMesh.new(), accent_mat, leg)
		(knee.mesh as BoxMesh).size = Vector3(0.115, 0.04, 0.1)
		knee.position = Vector3(0, -0.14, -0.06)
		if side < 0.0:
			leg_left = leg
		else:
			leg_right = leg

	var back_crystal := _mesh(BoxMesh.new(), glow_mat, pivot)
	(back_crystal.mesh as BoxMesh).size = Vector3(0.1, 0.22, 0.06)
	back_crystal.position = Vector3(0, 0.12, 0.22)
	back_crystal.rotation.x = 0.4


func _mesh(mesh: Mesh, material: Material, parent: Node3D) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(instance)
	return instance


func _add_halo(parent: Node3D, at: Vector3, size: float, color: Color,
		strength: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var halo := MeshInstance3D.new()
	halo.mesh = quad
	halo.material_override = Palette.glow_material(color, strength, 2.0)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.extra_cull_margin = 2.0
	halo.position = at
	parent.add_child(halo)
	return halo


func _build_aura() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.9, 1.9)
	aura = MeshInstance3D.new()
	aura.mesh = quad
	aura_material = ShaderMaterial.new()
	aura_material.shader = Palette.GLOW_SHADER
	aura_material.set_shader_parameter("tint", accent)
	aura_material.set_shader_parameter("strength", 0.22)
	aura_material.set_shader_parameter("power", 2.6)
	aura.material_override = aura_material
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aura.extra_cull_margin = 3.0
	aura.position = Vector3(0, 0.75, 0.05)
	add_child(aura)


func _build_shadow() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.65, 1.65)
	shadow = MeshInstance3D.new()
	shadow.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = SHADOW_SHADER
	shadow.material_override = mat
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.rotation.x = -PI * 0.5
	shadow.position = Vector3(0, 0.02, 0)
	add_child(shadow)


func _build_light() -> void:
	light = OmniLight3D.new()
	light.light_color = accent
	light.light_energy = 1.6
	light.omni_range = 7.0
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.position = Vector3(0, 1.1, 0.15)
	add_child(light)


func _build_trail() -> void:
	trail_mesh = ImmediateMesh.new()
	trail_material = StandardMaterial3D.new()
	trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_material.vertex_color_use_as_albedo = true
	trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	trail_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	trail_material.disable_receive_shadows = true
	trail_node = MeshInstance3D.new()
	trail_node.mesh = trail_mesh
	trail_node.material_override = trail_material
	trail_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail_node.top_level = true
	add_child(trail_node)


func _apply_accent(color: Color) -> void:
	accent = color
	if accent_mat == null:
		return
	accent_mat.albedo_color = color
	accent_mat.emission = color
	accent_mat.emission_energy_multiplier = 2.8
	glow_mat.albedo_color = color
	glow_mat.emission = color
	light.light_color = color
	aura_material.set_shader_parameter("tint", color)


func set_accent(color: Color) -> void:
	_apply_accent(color)


func set_rush(active: bool) -> void:
	rush = active
	aura_material.set_shader_parameter("strength", 0.5 if active else 0.22)
	aura_material.set_shader_parameter("tint", Palette.GOLD if active else accent)
	light.light_energy = 2.5 if active else 1.6
	trail_rush = active


func set_ground_visible(visible_now: bool) -> void:
	if shadow != null:
		shadow.visible = visible_now and alive


func reset() -> void:
	lane = 1
	x = 0.0
	y = 0.0
	vy = 0.0
	grounded = true
	jumps_used = 0
	sliding = false
	slide_time = 0.0
	dive = false
	alive = true
	coyote = COYOTE_TIME
	jump_buffer = 0.0
	rush = false
	run_phase = 0.0
	idle_phase = 0.0
	stretch = 0.0
	spin_time = 0.0
	death_time = 0.0
	position = Vector3(0, 0, position.z)
	visual.visible = true
	visual.rotation = Vector3.ZERO
	visual.scale = Vector3.ONE
	visual.position = Vector3.ZERO
	pivot.rotation = Vector3.ZERO
	pivot.position = Vector3(0, 0.72, 0)
	if leg_left != null:
		leg_left.rotation = Vector3.ZERO
		leg_right.rotation = Vector3.ZERO
		arm_left.rotation = Vector3.ZERO
		arm_right.rotation = Vector3.ZERO
	if trail_mesh != null:
		trail_mesh.clear_surfaces()
	trail_points.clear()
	set_ground_visible(true)
	set_rush(false)


func request_lane(direction: int) -> bool:
	if not alive or direction == 0:
		return false
	var target := clampi(lane + signi(direction), 0, 2)
	if target == lane:
		return false
	lane = target
	return true


func request_jump() -> bool:
	if not alive:
		return false
	if grounded or coyote > 0.0:
		_do_jump(JUMP_VELOCITY)
		grounded = false
		coyote = 0.0
		sliding = false
		slide_time = 0.0
		jumps_used = 1
		return true
	if jumps_used < 2:
		_do_jump(DOUBLE_VELOCITY)
		jumps_used += 1
		spin_time = 0.36
		return true
	jump_buffer = JUMP_BUFFER
	return false


func request_slide() -> bool:
	if not alive:
		return false
	if grounded:
		sliding = true
		slide_time = 0.55
		stretch = -0.1
		return true
	if not dive:
		dive = true
		vy = minf(vy, -21.0)
		sliding = false
		return true
	return false


func _do_jump(velocity: float) -> void:
	vy = velocity
	grounded = false
	stretch = 0.16
	jumped.emit(1 if jumps_used == 0 else 2)


func tick(delta: float, has_ground: bool, speed: float) -> void:
	speed_ref = speed
	if not alive:
		_animate_dead(delta)
		_decay_trail(delta)
		return

	idle_phase += delta
	run_phase += delta * (4.5 + speed * 0.38)

	if jump_buffer > 0.0:
		jump_buffer = maxf(0.0, jump_buffer - delta)
	if slide_time > 0.0:
		slide_time -= delta
		if slide_time <= 0.0:
			sliding = false
	if spin_time > 0.0:
		spin_time = maxf(0.0, spin_time - delta)

	if grounded:
		coyote = COYOTE_TIME
		if has_ground:
			y = 0.0
			vy = 0.0
			jumps_used = 0
			sliding = slide_time > 0.0
		else:
			grounded = false
			vy = 0.0
	else:
		coyote = maxf(0.0, coyote - delta)
		vy -= GRAVITY * delta
		y += vy * delta
		if y <= 0.0 and has_ground:
			var impact := clampf(-vy / 22.0, 0.2, 1.2)
			var was_dive := dive
			y = 0.0
			vy = 0.0
			grounded = true
			jumps_used = 0
			coyote = COYOTE_TIME
			sliding = false
			slide_time = 0.0
			dive = false
			stretch = -0.16 * impact - (0.1 if was_dive else 0.0)
			spin_time = 0.0
			landed.emit(impact, was_dive)
			if jump_buffer > 0.0:
				jump_buffer = 0.0
				request_jump()
		elif y <= 0.0 and not has_ground:
			# Dans le vide : on continue de tomber.
			grounded = false

	x = move_toward(x, LANES[lane], LANE_SPEED * delta)
	position = Vector3(x, y, position.z)

	if sliding:
		pivot.position.y = 0.46
		visual.scale.y = 0.62
	else:
		pivot.position.y = 0.72
		visual.scale.y = 1.0

	stretch = lerp(stretch, 0.0, minf(1.0, delta * 9.0))
	var sx := 1.0 - stretch * 0.5
	visual.scale.x = sx
	visual.scale.z = sx
	visual.scale.y *= 1.0 + stretch * 0.7

	_animate(delta, speed)
	_update_trail(delta)
	shadow.scale = Vector3.ONE * clampf(1.0 - y * 0.16, 0.4, 1.0)
	shadow.position = Vector3(0, 0.02 - y, 0)


func _animate(delta: float, speed: float) -> void:
	var lane_delta: float = LANES[lane] - x
	var tilt := clampf(-lane_delta * 0.22, -0.3, 0.3)
	visual.rotation.z = lerp(visual.rotation.z, tilt, minf(1.0, delta * 12.0))

	if spin_time > 0.0:
		visual.rotation.y += delta * TAU * 2.6
	else:
		visual.rotation.y = lerp(visual.rotation.y, 0.0, minf(1.0, delta * 14.0))

	var swing := sin(run_phase)
	if sliding:
		leg_left.rotation.x = lerp(leg_left.rotation.x, 1.0, delta * 16.0)
		leg_right.rotation.x = lerp(leg_right.rotation.x, 0.8, delta * 16.0)
		arm_left.rotation.x = lerp(arm_left.rotation.x, -0.7, delta * 14.0)
		arm_right.rotation.x = lerp(arm_right.rotation.x, -0.7, delta * 14.0)
		pivot.rotation.x = lerp(pivot.rotation.x, -0.55, delta * 14.0)
	elif not grounded:
		var tuck := 0.5 if vy > 0.0 else 0.2
		leg_left.rotation.x = lerp(leg_left.rotation.x, -0.75 - tuck, delta * 9.0)
		leg_right.rotation.x = lerp(leg_right.rotation.x, 0.55 + tuck, delta * 9.0)
		arm_left.rotation.x = lerp(arm_left.rotation.x, -1.5, delta * 9.0)
		arm_right.rotation.x = lerp(arm_right.rotation.x, -1.5, delta * 9.0)
		pivot.rotation.x = lerp(pivot.rotation.x, -0.28, delta * 8.0)
		pivot.rotation.z = lerp(pivot.rotation.z, -tilt * 0.4, delta * 10.0)
	elif speed > 1.0:
		leg_left.rotation.x = swing * 0.85
		leg_right.rotation.x = -swing * 0.85
		arm_left.rotation.x = -swing * 0.7
		arm_right.rotation.x = swing * 0.7
		pivot.rotation.x = lerp(pivot.rotation.x, -0.16, delta * 10.0)
		pivot.rotation.z = lerp(pivot.rotation.z, 0.0, delta * 10.0)
		pivot.position.y += absf(sin(run_phase * 2.0)) * 0.03
	else:
		leg_left.rotation.x = lerp(leg_left.rotation.x, 0.0, delta * 8.0)
		leg_right.rotation.x = lerp(leg_right.rotation.x, 0.0, delta * 8.0)
		arm_left.rotation.x = lerp(arm_left.rotation.x, 0.0, delta * 8.0)
		arm_right.rotation.x = lerp(arm_right.rotation.x, 0.0, delta * 8.0)
		pivot.position.y = 0.72 + sin(idle_phase * 2.2) * 0.018
		pivot.rotation.x = lerp(pivot.rotation.x, 0.0, delta * 8.0)


func _update_trail(delta: float) -> void:
	if speed_ref > 0.5 and alive:
		trail_points.append({
			"pos": global_position + Vector3(0, 0.82, 0.18),
			"age": 0.0,
		})
		while trail_points.size() > 20:
			trail_points.pop_front()
	_decay_trail(delta)


func _decay_trail(delta: float) -> void:
	var reversed: Array[Dictionary] = []
	for point in trail_points:
		point["age"] = float(point["age"]) + delta
		if float(point["age"]) < 0.34:
			reversed.append(point)
	trail_points = reversed
	_rebuild_trail()


func _rebuild_trail() -> void:
	trail_mesh.clear_surfaces()
	if trail_points.size() < 2:
		return
	var count := trail_points.size()
	trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, trail_material)
	for i in count:
		var point: Dictionary = trail_points[i]
		var pos: Vector3 = point["pos"]
		var next_pos: Vector3 = trail_points[mini(i + 1, count - 1)]["pos"]
		var prev_pos: Vector3 = trail_points[maxi(i - 1, 0)]["pos"]
		var tangent := (pos - next_pos).normalized()
		if tangent.length_squared() < 0.001:
			tangent = Vector3(0, 0, 1)
		var side := tangent.cross(Vector3.UP).normalized()
		if side.length_squared() < 0.001:
			side = Vector3.RIGHT
		var t := float(i) / float(maxi(1, count - 1))
		var width := (0.16 + 0.22 * (1.0 - t)) * (1.0 - t * 0.35)
		var alpha := (1.0 - t) * 0.55
		var base := Palette.GOLD if trail_rush else accent
		var color := base.lerp(Palette.MAGENTA, t * 0.75)
		color.a = alpha
		trail_mesh.surface_set_color(color)
		trail_mesh.surface_add_vertex(pos + side * width)
		trail_mesh.surface_set_color(color)
		trail_mesh.surface_add_vertex(pos - side * width)
	trail_mesh.surface_end()


func _animate_dead(delta: float) -> void:
	death_time += delta
	visual.rotation.x = minf(visual.rotation.x + delta * 5.0, 1.7)
	visual.rotation.z = sin(death_time * 6.0) * 0.25
	visual.position.y = maxf(visual.position.y - delta * 1.8, -0.4)
	visual.scale = visual.scale.lerp(Vector3(0.9, 0.9, 0.9), delta * 2.0)


func die(kind: String = "hit") -> void:
	if not alive:
		return
	alive = false
	grounded = false
	dive = false
	sliding = false
	death_time = 0.0
	aura.visible = false
	shadow.visible = false
	light.light_energy = 0.4
	died.emit(kind)


func hitbox() -> Dictionary:
	return {
		"x": position.x,
		"y": position.y,
		"z": position.z,
		"half_w": HALF_WIDTH,
		"top": SLIDE_HEIGHT if sliding else HEIGHT,
	}
