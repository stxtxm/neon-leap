extends Node3D
## Surfeur de Shorebreak Surfers : silhouette cartoon inspirée des jeux
## d'arcade, planche détaillée, pose de carve, saut/double saut,
## accroupissement, chute et sillage d'écume.

signal jumped(kind: int)
signal landed(force: float, dive: bool)
signal trick_scored(label: String, points: int)
signal died(kind: String)

const Palette = preload("res://scripts/palette.gd")
const Wave = preload("res://scripts/wave.gd")
const SHADOW_SHADER = preload("res://shaders/shadow.gdshader")

const HALF_WIDTH := 0.36
const HEIGHT := 1.28
const SLIDE_HEIGHT := 0.6
const JUMP_VELOCITY := 10.6
const DOUBLE_VELOCITY := 9.4
const GRAVITY := 32.0
const COYOTE_TIME := 0.1
const JUMP_BUFFER := 0.12
const TUBE_EXIT_POINTS := 60

# Glisse continue : la planche carve sur toute la face, sans couloirs.
const CARVE_LIMIT := 2.9
const CARVE_SPEED := 6.2
const CARVE_ACCEL := 20.0
const SPIN_RATE := 4.4
const SPIN_BAIL := 0.72 * PI
const SPIN_CLEAN := 0.8

var x := 0.0
var y := 0.0
var vy := 0.0
var steer_input := 0.0
var steer_velocity := 0.0
var carve := 0.0
var air_spin := 0.0
var grounded := true
var jumps_used := 0
var sliding := false
var slide_time := 0.0
var dive := false
var slide_exit_pending := false
var _was_sliding := false
var alive := true
var coyote := COYOTE_TIME
var jump_buffer := 0.0
var rush := false
var speed_ref := 0.0
var invincible := 0.0
var air_time := 0.0
## Sens du run (+1 = vers -z, -1 = vers +z) et horloge locale : la houle
## voyage, donc la hauteur du sol dépend aussi du temps écoulé.
var direction := 1.0
var anim_time := 0.0
## Poses de tricks : grab (main vers la planche) et pump (accroupi).
var grab_timer := 0.0
var pumping := false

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
var spray: CPUParticles3D
var spray_material: ShaderMaterial
var trail_node: MeshInstance3D
var trail_mesh: ImmediateMesh
var trail_material: StandardMaterial3D
var trail_points: Array[Dictionary] = []

var accent := Palette.CYAN
var suit_mat: StandardMaterial3D
var skin_mat: StandardMaterial3D
var hair_mat: StandardMaterial3D
var dark_mat: StandardMaterial3D
var board_mat: StandardMaterial3D
var deck_mat: StandardMaterial3D
var shorts_mat: StandardMaterial3D
var shoe_mat: StandardMaterial3D
var sole_mat: StandardMaterial3D
var eye_mat: StandardMaterial3D
var accent_mat: StandardMaterial3D
var glow_mat: StandardMaterial3D
var visor_mat: StandardMaterial3D

var run_phase := 0.0
var idle_phase := 0.0
var stretch := 0.0
var death_time := 0.0
var trail_rush := false


func _ready() -> void:
	_build_body()
	_build_trail()
	_build_aura()
	_build_shadow()
	_build_light()
	_build_spray()
	_apply_accent(accent)


func _build_body() -> void:
	visual = Node3D.new()
	add_child(visual)

	# ------------------------------------------------------------ la planche

	suit_mat = Palette.standard(Color("#f2a58c"), Color("#f7c4ae"), 0.08, 0.0, 0.7)
	skin_mat = Palette.standard(Color("#f0c8a0"), Color("#f7ddb8"), 0.02, 0.0, 0.75)
	hair_mat = Palette.standard(Color("#6b4a3a"), Color("#8a6350"), 0.02, 0.0, 0.85)
	dark_mat = Palette.standard(Color("#5a6b70"), Color("#7d9296"), 0.04, 0.0, 0.6)
	board_mat = Palette.standard(Color("#f0a37e"), Color("#f7c4a4"), 0.18, 0.0, 0.5)
	deck_mat = Palette.standard(Color("#fff3dd"), Color("#ffedd0"), 0.12, 0.0, 0.7)
	shorts_mat = Palette.standard(Color("#7fc4bb"), Color("#a5ddd4"), 0.06, 0.0, 0.65)
	shoe_mat = Palette.standard(Color("#fffaf0"), Color("#ffe9c8"), 0.08, 0.0, 0.6)
	sole_mat = Palette.standard(Color("#fff6e6"), Color("#f2ddb8"), 0.04, 0.0, 0.75)
	eye_mat = Palette.standard(Color("#fffaf0"), Color("#ffffff"), 0.1, 0.0, 0.5)
	accent_mat = Palette.neon(accent, 0.9)
	glow_mat = Palette.standard(accent, accent, 1.6, 0.0, 0.4)
	visor_mat = Palette.standard(Color("#4a5a60"), Color("#8fd8cf"), 0.4, 0.0, 0.3)

	var board := Node3D.new()
	board.name = "Board"
	board.position = Vector3(0, 0.10, 0)
	visual.add_child(board)

	# Pont plat, nose et tail arrondis : une vraie planche de shortboard.
	var deck := _mesh(BoxMesh.new(), board_mat, board)
	(deck.mesh as BoxMesh).size = Vector3(0.6, 0.075, 1.76)
	deck.position = Vector3(0, 0.045, 0.02)

	for tip_z in [-0.86, 0.88]:
		var cap := _mesh(CapsuleMesh.new(), board_mat, board)
		(cap.mesh as CapsuleMesh).radius = 0.3
		(cap.mesh as CapsuleMesh).height = 0.52 if tip_z < 0.0 else 0.42
		(cap.mesh as CapsuleMesh).radial_segments = 16
		(cap.mesh as CapsuleMesh).rings = 6
		cap.rotation.x = PI * 0.5
		cap.scale = Vector3(1.0, 1.0, 0.125)
		cap.position = Vector3(0, 0.045, tip_z)

	var stringer := _mesh(BoxMesh.new(), deck_mat, board)
	(stringer.mesh as BoxMesh).size = Vector3(0.05, 0.012, 1.7)
	stringer.position = Vector3(0, 0.088, 0.02)

	for side in [-1.0, 1.0]:
		var rail := _mesh(BoxMesh.new(), accent_mat, board)
		(rail.mesh as BoxMesh).size = Vector3(0.045, 0.028, 1.6)
		rail.position = Vector3(0.285 * side, 0.062, 0.02)

	var nose_patch := _mesh(BoxMesh.new(), accent_mat, board)
	(nose_patch.mesh as BoxMesh).size = Vector3(0.16, 0.014, 0.2)
	nose_patch.position = Vector3(0, 0.09, -0.75)

	var pad := _mesh(BoxMesh.new(), dark_mat, board)
	(pad.mesh as BoxMesh).size = Vector3(0.24, 0.016, 0.32)
	pad.position = Vector3(0, 0.09, 0.62)
	for i in 3:
		var ridge := _mesh(BoxMesh.new(), accent_mat, board)
		(ridge.mesh as BoxMesh).size = Vector3(0.22, 0.008, 0.03)
		ridge.position = Vector3(0, 0.10, 0.53 + float(i) * 0.07)

	var fin := _mesh(BoxMesh.new(), dark_mat, board)
	(fin.mesh as BoxMesh).size = Vector3(0.035, 0.2, 0.24)
	fin.position = Vector3(0.0, -0.07, 0.8)
	fin.rotation.x = -0.14

	# ------------------------------------------------------------ le surfeur

	pivot = Node3D.new()
	pivot.position = Vector3(0, 0.72, 0)
	visual.add_child(pivot)

	# Torse compact, sweat corail et poche dorsale : proportions cartoon.
	var torso := _mesh(CapsuleMesh.new(), suit_mat, pivot)
	(torso.mesh as CapsuleMesh).radius = 0.195
	(torso.mesh as CapsuleMesh).height = 0.48
	torso.position = Vector3(0, 0.03, 0)
	torso.scale = Vector3(1.0, 1.0, 0.82)

	var torso_hem := _mesh(BoxMesh.new(), suit_mat, pivot)
	(torso_hem.mesh as BoxMesh).size = Vector3(0.33, 0.07, 0.25)
	torso_hem.position = Vector3(0, -0.19, 0)

	var pocket := _mesh(BoxMesh.new(), board_mat, pivot)
	(pocket.mesh as BoxMesh).size = Vector3(0.2, 0.1, 0.02)
	pocket.position = Vector3(0, -0.02, -0.163)

	var logo := _mesh(BoxMesh.new(), accent_mat, pivot)
	(logo.mesh as BoxMesh).size = Vector3(0.05, 0.05, 0.014)
	logo.position = Vector3(0, 0.11, -0.171)
	logo.rotation.z = PI * 0.25

	var zip := _mesh(BoxMesh.new(), dark_mat, pivot)
	(zip.mesh as BoxMesh).size = Vector3(0.016, 0.22, 0.016)
	zip.position = Vector3(0, 0.08, -0.18)

	var hood := _mesh(SphereMesh.new(), suit_mat, pivot)
	(hood.mesh as SphereMesh).radius = 0.15
	(hood.mesh as SphereMesh).height = 0.3
	(hood.mesh as SphereMesh).radial_segments = 12
	(hood.mesh as SphereMesh).rings = 6
	hood.position = Vector3(0, 0.26, 0.12)
	hood.scale = Vector3(1.2, 0.62, 0.95)

	for side in [-1.0, 1.0]:
		var shoulder := _mesh(SphereMesh.new(), suit_mat, pivot)
		(shoulder.mesh as SphereMesh).radius = 0.085
		(shoulder.mesh as SphereMesh).height = 0.17
		(shoulder.mesh as SphereMesh).radial_segments = 10
		(shoulder.mesh as SphereMesh).rings = 5
		shoulder.position = Vector3(0.2 * side, 0.19, 0)
		shoulder.scale = Vector3(1.15, 0.9, 1.0)

		var strap := _mesh(BoxMesh.new(), dark_mat, pivot)
		(strap.mesh as BoxMesh).size = Vector3(0.038, 0.3, 0.02)
		strap.position = Vector3(0.1 * side, 0.1, -0.16)
		strap.rotation.z = 0.08 * side

	var pack := _mesh(BoxMesh.new(), shorts_mat, pivot)
	(pack.mesh as BoxMesh).size = Vector3(0.24, 0.28, 0.12)
	pack.position = Vector3(0, 0.07, 0.21)

	var buckle := _mesh(BoxMesh.new(), glow_mat, pivot)
	(buckle.mesh as BoxMesh).size = Vector3(0.06, 0.06, 0.02)
	buckle.position = Vector3(0, 0.02, 0.275)
	_add_halo(pivot, Vector3(0, 0.02, 0.29), 0.5, accent, 0.3)

	var neck := _mesh(CylinderMesh.new(), skin_mat, pivot)
	(neck.mesh as CylinderMesh).top_radius = 0.075
	(neck.mesh as CylinderMesh).bottom_radius = 0.09
	(neck.mesh as CylinderMesh).height = 0.12
	neck.position = Vector3(0, 0.31, 0)

	var head := _mesh(SphereMesh.new(), skin_mat, pivot)
	(head.mesh as SphereMesh).radius = 0.215
	(head.mesh as SphereMesh).height = 0.43
	(head.mesh as SphereMesh).radial_segments = 16
	(head.mesh as SphereMesh).rings = 8
	head.position = Vector3(0, 0.44, 0)
	head.scale = Vector3(1.0, 1.02, 0.96)

	for side in [-1.0, 1.0]:
		var ear := _mesh(SphereMesh.new(), skin_mat, pivot)
		(ear.mesh as SphereMesh).radius = 0.045
		(ear.mesh as SphereMesh).height = 0.09
		(ear.mesh as SphereMesh).radial_segments = 8
		(ear.mesh as SphereMesh).rings = 4
		ear.position = Vector3(0.205 * side, 0.44, 0)

	var hair := _mesh(SphereMesh.new(), hair_mat, pivot)
	(hair.mesh as SphereMesh).radius = 0.222
	(hair.mesh as SphereMesh).height = 0.444
	(hair.mesh as SphereMesh).radial_segments = 16
	(hair.mesh as SphereMesh).rings = 8
	hair.position = Vector3(0, 0.475, 0.035)
	hair.scale = Vector3(1.03, 0.86, 0.92)

	var quiff := _mesh(BoxMesh.new(), hair_mat, pivot)
	(quiff.mesh as BoxMesh).size = Vector3(0.17, 0.13, 0.2)
	quiff.position = Vector3(0.03, 0.62, -0.055)
	quiff.rotation.z = -0.18

	for side in [-1.0, 1.0]:
		var sideburn := _mesh(BoxMesh.new(), hair_mat, pivot)
		(sideburn.mesh as BoxMesh).size = Vector3(0.028, 0.11, 0.05)
		sideburn.position = Vector3(0.205 * side, 0.44, -0.03)

	var band := _mesh(BoxMesh.new(), accent_mat, pivot)
	(band.mesh as BoxMesh).size = Vector3(0.3, 0.045, 0.03)
	band.position = Vector3(0, 0.525, -0.212)

	for side in [-1.0, 1.0]:
		var brow := _mesh(BoxMesh.new(), hair_mat, pivot)
		(brow.mesh as BoxMesh).size = Vector3(0.09, 0.022, 0.02)
		brow.position = Vector3(0.085 * side, 0.53, -0.21)
		brow.rotation.z = 0.1 * side

	for side in [-1.0, 1.0]:
		var eye := _mesh(SphereMesh.new(), eye_mat, pivot)
		(eye.mesh as SphereMesh).radius = 0.062
		(eye.mesh as SphereMesh).height = 0.124
		(eye.mesh as SphereMesh).radial_segments = 10
		(eye.mesh as SphereMesh).rings = 5
		eye.position = Vector3(0.082 * side, 0.465, -0.2)
		eye.scale = Vector3(1.0, 1.25, 0.55)

		var pupil := _mesh(SphereMesh.new(), hair_mat, pivot)
		(pupil.mesh as SphereMesh).radius = 0.03
		(pupil.mesh as SphereMesh).height = 0.06
		(pupil.mesh as SphereMesh).radial_segments = 8
		(pupil.mesh as SphereMesh).rings = 4
		pupil.position = Vector3(0.082 * side, 0.465, -0.232)
		pupil.scale = Vector3(1.0, 1.1, 0.5)

		var glint := _mesh(SphereMesh.new(), eye_mat, pivot)
		(glint.mesh as SphereMesh).radius = 0.012
		(glint.mesh as SphereMesh).height = 0.024
		(glint.mesh as SphereMesh).radial_segments = 6
		(glint.mesh as SphereMesh).rings = 3
		glint.position = Vector3(0.07 * side, 0.484, -0.252)

	var nose := _mesh(SphereMesh.new(), skin_mat, pivot)
	(nose.mesh as SphereMesh).radius = 0.038
	(nose.mesh as SphereMesh).height = 0.076
	(nose.mesh as SphereMesh).radial_segments = 8
	(nose.mesh as SphereMesh).rings = 4
	nose.position = Vector3(0, 0.425, -0.22)

	var teeth := _mesh(BoxMesh.new(), eye_mat, pivot)
	(teeth.mesh as BoxMesh).size = Vector3(0.062, 0.012, 0.012)
	teeth.position = Vector3(0, 0.372, -0.216)

	var mouth := _mesh(BoxMesh.new(), dark_mat, pivot)
	(mouth.mesh as BoxMesh).size = Vector3(0.1, 0.026, 0.02)
	mouth.position = Vector3(0, 0.362, -0.211)
	for side in [-1.0, 1.0]:
		var corner := _mesh(BoxMesh.new(), dark_mat, pivot)
		(corner.mesh as BoxMesh).size = Vector3(0.032, 0.018, 0.018)
		corner.position = Vector3(0.05 * side, 0.377, -0.214)
		corner.rotation.z = 0.45 * side

	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(0.235 * side, 0.18, 0)
		pivot.add_child(arm)
		var sleeve := _mesh(CapsuleMesh.new(), suit_mat, arm)
		(sleeve.mesh as CapsuleMesh).radius = 0.075
		(sleeve.mesh as CapsuleMesh).height = 0.3
		sleeve.position = Vector3(0, -0.13, 0)
		var cuff := _mesh(BoxMesh.new(), accent_mat, arm)
		(cuff.mesh as BoxMesh).size = Vector3(0.11, 0.03, 0.11)
		cuff.position = Vector3(0, -0.255, 0)
		var forearm := _mesh(CapsuleMesh.new(), skin_mat, arm)
		(forearm.mesh as CapsuleMesh).radius = 0.06
		(forearm.mesh as CapsuleMesh).height = 0.22
		forearm.position = Vector3(0, -0.33, 0)
		var wristband := _mesh(BoxMesh.new(), accent_mat, arm)
		(wristband.mesh as BoxMesh).size = Vector3(0.1, 0.025, 0.1)
		wristband.position = Vector3(0, -0.395, 0)
		var hand := _mesh(SphereMesh.new(), skin_mat, arm)
		(hand.mesh as SphereMesh).radius = 0.073
		(hand.mesh as SphereMesh).height = 0.146
		(hand.mesh as SphereMesh).radial_segments = 8
		(hand.mesh as SphereMesh).rings = 4
		hand.position = Vector3(0, -0.45, 0)
		if side < 0.0:
			arm_left = arm
		else:
			arm_right = arm

	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		# Appuis décalés avant/arrière pour une pose de carve crédible.
		leg.position = Vector3(0.10 * side, -0.1, -0.30 if side < 0.0 else 0.26)
		pivot.add_child(leg)
		var shorts := _mesh(CapsuleMesh.new(), shorts_mat, leg)
		(shorts.mesh as CapsuleMesh).radius = 0.105
		(shorts.mesh as CapsuleMesh).height = 0.24
		shorts.position = Vector3(0, -0.04, 0)
		var shorts_hem := _mesh(BoxMesh.new(), accent_mat, leg)
		(shorts_hem.mesh as BoxMesh).size = Vector3(0.17, 0.03, 0.17)
		shorts_hem.position = Vector3(0, -0.155, 0)
		var shin := _mesh(CapsuleMesh.new(), skin_mat, leg)
		(shin.mesh as CapsuleMesh).radius = 0.065
		(shin.mesh as CapsuleMesh).height = 0.22
		shin.position = Vector3(0, -0.22, 0)
		var sock := _mesh(BoxMesh.new(), eye_mat, leg)
		(sock.mesh as BoxMesh).size = Vector3(0.11, 0.04, 0.12)
		sock.position = Vector3(0, -0.315, 0)
		var shoe := _mesh(BoxMesh.new(), shoe_mat, leg)
		(shoe.mesh as BoxMesh).size = Vector3(0.17, 0.085, 0.3)
		shoe.position = Vector3(0, -0.355, -0.04)
		var toe := _mesh(BoxMesh.new(), visor_mat, leg)
		(toe.mesh as BoxMesh).size = Vector3(0.13, 0.055, 0.09)
		toe.position = Vector3(0, -0.36, -0.19)
		var sole := _mesh(BoxMesh.new(), sole_mat, leg)
		(sole.mesh as BoxMesh).size = Vector3(0.19, 0.045, 0.33)
		sole.position = Vector3(0, -0.41, -0.045)
		for i in 3:
			var lace := _mesh(BoxMesh.new(), accent_mat, leg)
			(lace.mesh as BoxMesh).size = Vector3(0.09, 0.012, 0.02)
			lace.position = Vector3(0, -0.307, -0.02 + float(i) * 0.05)
		if side < 0.0:
			leg_left = leg
		else:
			leg_right = leg


func _mesh(mesh: Mesh, material: Material, parent: Node3D) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	# Le corps du surfeur est petit : les ombres portées par le soleil ne
	# changent rien de lisible, on garde juste le blob au sol.
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	quad.size = Vector2(1.4, 1.4)
	aura = MeshInstance3D.new()
	aura.mesh = quad
	aura_material = ShaderMaterial.new()
	aura_material.shader = Palette.GLOW_SHADER
	aura_material.set_shader_parameter("tint", accent)
	aura_material.set_shader_parameter("strength", 0.16)
	aura_material.set_shader_parameter("power", 2.6)
	aura.material_override = aura_material
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aura.extra_cull_margin = 3.0
	aura.position = Vector3(0, 0.62, 0.05)
	add_child(aura)


func _build_shadow() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.5, 1.5)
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
	light.light_energy = 1.3
	light.omni_range = 5.5
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.position = Vector3(0, 1.0, 0.1)
	add_child(light)


func _build_spray() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.1, 0.1)
	spray_material = ShaderMaterial.new()
	spray_material.shader = Palette.GLOW_SHADER
	spray_material.set_shader_parameter("tint", Palette.FOAM)
	spray_material.set_shader_parameter("strength", 0.45)
	spray_material.set_shader_parameter("power", 2.4)
	spray = CPUParticles3D.new()
	spray.amount = 22
	spray.lifetime = 0.55
	spray.preprocess = 0.3
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spray.emission_box_extents = Vector3(0.34, 0.04, 0.16)
	spray.direction = Vector3(0, 0.85, 0.7)
	spray.spread = 42.0
	spray.gravity = Vector3(0, -6.0, 0)
	spray.initial_velocity_min = 1.2
	spray.initial_velocity_max = 2.6
	spray.scale_amount_min = 0.35
	spray.scale_amount_max = 0.85
	spray.color = Palette.FOAM
	spray.mesh = quad
	spray.material_override = spray_material
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.position = Vector3(0, 0.24, 0.72)
	spray.emitting = false
	add_child(spray)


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
	accent_mat.emission_energy_multiplier = 2.6
	glow_mat.albedo_color = color
	glow_mat.emission = color
	light.light_color = color
	aura_material.set_shader_parameter("tint", color)
	if spray_material != null:
		spray_material.set_shader_parameter("tint", color.lerp(Palette.FOAM, 0.55))


func set_accent(color: Color) -> void:
	_apply_accent(color)


func set_rush(active: bool) -> void:
	rush = active
	aura_material.set_shader_parameter("strength", 0.42 if active else 0.16)
	aura_material.set_shader_parameter("tint", Palette.GOLD if active else accent)
	light.light_energy = 2.2 if active else 1.3
	trail_rush = active


func set_ground_visible(visible_now: bool) -> void:
	if shadow != null:
		shadow.visible = visible_now and alive


func reset() -> void:
	x = 0.0
	y = 0.0
	vy = 0.0
	steer_input = 0.0
	steer_velocity = 0.0
	carve = 0.0
	air_spin = 0.0
	grounded = true
	jumps_used = 0
	sliding = false
	slide_time = 0.0
	dive = false
	slide_exit_pending = false
	_was_sliding = false
	alive = true
	coyote = COYOTE_TIME
	jump_buffer = 0.0
	rush = false
	invincible = 0.0
	air_time = 0.0
	grab_timer = 0.0
	pumping = false
	run_phase = 0.0
	idle_phase = 0.0
	stretch = 0.0
	death_time = 0.0
	position = Vector3(0, Wave.ground_at(0.0), position.z)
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
	if spray != null:
		spray.emitting = false
	if trail_mesh != null:
		trail_mesh.clear_surfaces()
	trail_points.clear()
	set_ground_visible(true)
	set_rush(false)


func set_steer(value: float) -> void:
	if not alive:
		steer_input = 0.0
		return
	steer_input = clampf(value, -1.0, 1.0)


func request_jump() -> bool:
	if not alive:
		return false
	if grounded or coyote > 0.0:
		# Pop de houle : sauter en montée envoie plus haut, en descente moins.
		var lip := clampf(Wave.ground_slope_at(-position.z * direction, anim_time) * 2.4 + 0.45, 0.0, 1.0)
		_do_jump(JUMP_VELOCITY * (1.0 + lip * 0.28))
		grounded = false
		coyote = 0.0
		sliding = false
		slide_time = 0.0
		jumps_used = 1
		return true
	if jumps_used < 2:
		_do_jump(DOUBLE_VELOCITY)
		jumps_used += 1
		return true
	jump_buffer = JUMP_BUFFER
	return false


func request_slide() -> bool:
	if not alive:
		return false
	if grounded:
		sliding = true
		slide_time = 0.85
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
	air_time = 0.0
	stretch = 0.16
	jumped.emit(1 if jumps_used == 0 else 2)


func tick(delta: float, has_ground: bool, speed: float) -> void:
	speed_ref = speed
	if not alive:
		_animate_dead(delta)
		_decay_trail(delta)
		return

	anim_time += delta
	if grab_timer > 0.0:
		grab_timer = maxf(0.0, grab_timer - delta)

	var was_sliding: bool = _was_sliding

	idle_phase += delta
	run_phase += delta * (4.5 + speed * 0.38)

	if jump_buffer > 0.0:
		jump_buffer = maxf(0.0, jump_buffer - delta)
	if invincible > 0.0:
		invincible = maxf(0.0, invincible - delta)
	if slide_time > 0.0:
		slide_time -= delta
		if slide_time <= 0.0:
			sliding = false
	if not grounded:
		air_time += delta
		air_spin += steer_input * SPIN_RATE * delta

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
			var air := air_time
			air_time = 0.0
			var spin_mag := absf(air_spin)
			var turns := int(round(spin_mag / PI))
			var residual := absf(air_spin - roundf(air_spin / PI) * PI)
			air_spin = 0.0
			if spin_mag >= SPIN_BAIL and residual > SPIN_CLEAN:
				die("bail")
				return
			if slide_exit_pending:
				slide_exit_pending = false
				trick_scored.emit("TUBE", TUBE_EXIT_POINTS)
			y = 0.0
			vy = 0.0
			grounded = true
			jumps_used = 0
			coyote = COYOTE_TIME
			sliding = false
			slide_time = 0.0
			dive = false
			stretch = -0.16 * impact - (0.1 if was_dive else 0.0)
			visual.rotation.y = 0.0
			if spin_mag >= SPIN_BAIL and turns > 0:
				trick_scored.emit(str(turns * 180), turns * 150)
			if air > 0.55:
				var air_points := clampi(int((air - 0.45) * 90.0), 60, 450)
				trick_scored.emit("AIR TIME", air_points)
			landed.emit(impact, was_dive)
			if jump_buffer > 0.0:
				jump_buffer = 0.0
				request_jump()
		elif y <= 0.0 and not has_ground:
			# Au-dessus du récif : on continue de tomber.
			grounded = false

	var target_velocity := steer_input * CARVE_SPEED
	steer_velocity = move_toward(steer_velocity, target_velocity, CARVE_ACCEL * delta)
	x = clampf(x + steer_velocity * delta, -CARVE_LIMIT, CARVE_LIMIT)
	if absf(x) >= CARVE_LIMIT:
		steer_velocity = 0.0
	carve = lerpf(carve, steer_input, minf(1.0, delta * 12.0))
	# Le sol est la houle qui voyage : y = hauteur de saut au-dessus de
	# Wave.ground_at(distance, t), distance = -z * direction.
	position = Vector3(x, Wave.ground_at(-position.z * direction, anim_time) + y, position.z)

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

	if sliding and not was_sliding:
		slide_exit_pending = false
	if was_sliding and not sliding and not grounded:
		slide_exit_pending = true
	_was_sliding = sliding

	_animate(delta, speed)
	_update_trail(delta)
	if invincible > 0.0:
		visual.visible = int(invincible * 14.0) % 2 == 0
	else:
		visual.visible = true
	shadow.scale = Vector3.ONE * clampf(1.0 - y * 0.16, 0.4, 1.0)
	shadow.position = Vector3(0, 0.02 - y, 0)
	# L'ombre suit la pente de la houle (pitch sur x) + le lean du carve.
	var ground_pitch := atan(Wave.ground_slope_at(-position.z * direction, anim_time))
	shadow.rotation = Vector3(-PI * 0.5 + ground_pitch * 0.9, 0.0, -carve * 0.12)
	spray.emitting = alive and grounded and (speed > 2.0 or absf(carve) > 0.2)


func _animate(delta: float, speed: float) -> void:
	var tilt := clampf(-carve * 0.34, -0.34, 0.34)
	# La planche épouse la pente de la houle (pitch avant/arrière sur x),
	# le corps garde un léger roll latéral lié au carve (profondeur).
	var ground_pitch := atan(Wave.ground_slope_at(-position.z * direction, anim_time)) if grounded else 0.0
	visual.rotation.z = lerp(visual.rotation.z, tilt * 0.6, minf(1.0, delta * 12.0))
	pivot.rotation.z = lerp(pivot.rotation.z, -carve * 0.14, minf(1.0, delta * 9.0))
	# Appuis ouverts : buste tourné vers le large comme un vrai surfer.
	var body_yaw := -0.5 if grounded else 0.0
	pivot.rotation.y = lerp(pivot.rotation.y, body_yaw, minf(1.0, delta * 8.0))

	if grounded:
		visual.rotation.y = lerp(visual.rotation.y, 0.0, minf(1.0, delta * 14.0))
	else:
		visual.rotation.y = air_spin

	var sway := sin(run_phase * 0.8) * clampf(speed * 0.012, 0.0, 0.28)
	if sliding:
		leg_left.rotation.x = lerp(leg_left.rotation.x, 0.9, delta * 16.0)
		leg_right.rotation.x = lerp(leg_right.rotation.x, 0.55, delta * 16.0)
		leg_left.rotation.z = lerp(leg_left.rotation.z, -0.18, delta * 12.0)
		leg_right.rotation.z = lerp(leg_right.rotation.z, 0.18, delta * 12.0)
		arm_left.rotation.x = lerp(arm_left.rotation.x, 1.15, delta * 14.0)
		arm_right.rotation.x = lerp(arm_right.rotation.x, 1.15, delta * 14.0)
		arm_left.rotation.z = lerp(arm_left.rotation.z, -0.2, delta * 12.0)
		arm_right.rotation.z = lerp(arm_right.rotation.z, 0.2, delta * 12.0)
		pivot.rotation.x = lerp(pivot.rotation.x, -0.5, delta * 14.0)
		visual.rotation.x = lerp(visual.rotation.x, -0.5, delta * 10.0)
	elif not grounded:
		var tuck := 0.45 if vy > 0.0 else 0.2
		leg_left.rotation.x = lerp(leg_left.rotation.x, 0.35 + tuck, delta * 9.0)
		leg_right.rotation.x = lerp(leg_right.rotation.x, -0.25 - tuck, delta * 9.0)
		leg_left.rotation.z = lerp(leg_left.rotation.z, -0.1, delta * 9.0)
		leg_right.rotation.z = lerp(leg_right.rotation.z, 0.1, delta * 9.0)
		if grab_timer > 0.0:
			# Grab : une main vient chercher la planche, genoux pliés.
			arm_left.rotation.x = lerp(arm_left.rotation.x, 1.5, delta * 18.0)
			arm_left.rotation.z = lerp(arm_left.rotation.z, -0.35, delta * 18.0)
			arm_right.rotation.x = lerp(arm_right.rotation.x, 0.9, delta * 14.0)
			arm_right.rotation.z = lerp(arm_right.rotation.z, 0.5, delta * 14.0)
			pivot.rotation.x = lerp(pivot.rotation.x, -0.55, delta * 16.0)
			visual.rotation.x = lerp(visual.rotation.x, -0.4, delta * 12.0)
		else:
			arm_left.rotation.x = lerp(arm_left.rotation.x, -0.55, delta * 9.0)
			arm_right.rotation.x = lerp(arm_right.rotation.x, -0.55, delta * 9.0)
			arm_left.rotation.z = lerp(arm_left.rotation.z, -0.9, delta * 9.0)
			arm_right.rotation.z = lerp(arm_right.rotation.z, 0.9, delta * 9.0)
			pivot.rotation.x = lerp(pivot.rotation.x, -0.16, delta * 8.0)
			pivot.rotation.z = lerp(pivot.rotation.z, -tilt * 0.4, delta * 10.0)
			visual.rotation.x = lerp(visual.rotation.x, clampf(-vy * 0.012, -0.22, 0.22), delta * 7.0)
	elif pumping:
		# Pump : accroupi sur la planche, appuie pour charger la vitesse.
		leg_left.rotation.x = lerp(leg_left.rotation.x, 0.85, delta * 14.0)
		leg_right.rotation.x = lerp(leg_right.rotation.x, 0.75, delta * 14.0)
		leg_left.rotation.z = lerp(leg_left.rotation.z, -0.15, delta * 12.0)
		leg_right.rotation.z = lerp(leg_right.rotation.z, 0.15, delta * 12.0)
		arm_left.rotation.x = lerp(arm_left.rotation.x, 0.9, delta * 12.0)
		arm_right.rotation.x = lerp(arm_right.rotation.x, 0.9, delta * 12.0)
		arm_left.rotation.z = lerp(arm_left.rotation.z, -0.5, delta * 12.0)
		arm_right.rotation.z = lerp(arm_right.rotation.z, 0.5, delta * 12.0)
		pivot.rotation.x = lerp(pivot.rotation.x, 0.32, delta * 12.0)
		pivot.position.y = 0.72 - absf(sin(run_phase * 0.8)) * 0.02
		visual.rotation.x = lerp(visual.rotation.x, 0.04 + ground_pitch * 0.85, delta * 8.0)
	elif speed > 1.0:
		leg_left.rotation.x = lerp(leg_left.rotation.x, 0.25 + sway, delta * 9.0)
		leg_right.rotation.x = lerp(leg_right.rotation.x, -0.2 - sway, delta * 9.0)
		leg_left.rotation.z = lerp(leg_left.rotation.z, -0.06, delta * 9.0)
		leg_right.rotation.z = lerp(leg_right.rotation.z, 0.06, delta * 9.0)
		arm_left.rotation.x = lerp(arm_left.rotation.x, 0.55 - sway, delta * 9.0)
		arm_right.rotation.x = lerp(arm_right.rotation.x, -0.4 + sway, delta * 9.0)
		arm_left.rotation.z = lerp(arm_left.rotation.z, -0.55, delta * 9.0)
		arm_right.rotation.z = lerp(arm_right.rotation.z, 0.5, delta * 9.0)
		pivot.rotation.x = lerp(pivot.rotation.x, 0.06, delta * 10.0)
		pivot.rotation.z = lerp(pivot.rotation.z, -carve * 0.18, delta * 10.0)
		pivot.position.y = 0.72 - absf(sin(run_phase * 0.8)) * 0.035
		visual.rotation.x = lerp(visual.rotation.x, 0.04 + ground_pitch * 0.85, delta * 8.0)
	else:
		leg_left.rotation.x = lerp(leg_left.rotation.x, 0.12, delta * 8.0)
		leg_right.rotation.x = lerp(leg_right.rotation.x, -0.1, delta * 8.0)
		arm_left.rotation.x = lerp(arm_left.rotation.x, 0.1, delta * 8.0)
		arm_right.rotation.x = lerp(arm_right.rotation.x, -0.1, delta * 8.0)
		arm_left.rotation.z = lerp(arm_left.rotation.z, -0.45, delta * 8.0)
		arm_right.rotation.z = lerp(arm_right.rotation.z, 0.42, delta * 8.0)
		pivot.position.y = 0.72 + sin(idle_phase * 1.6) * 0.014
		pivot.rotation.x = lerp(pivot.rotation.x, 0.02, delta * 8.0)
		pivot.rotation.z = lerp(pivot.rotation.z, -carve * 0.14, delta * 8.0)
		visual.rotation.x = lerp(visual.rotation.x, ground_pitch * 0.85, delta * 8.0)


func _update_trail(delta: float) -> void:
	if speed_ref > 0.5 and alive and (grounded or y < 0.5):
		trail_points.append({
			"pos": Vector3(global_position.x,
				Wave.ground_at(-global_position.z * direction, anim_time) + 0.07,
				global_position.z + 0.55 * direction),
			"age": 0.0,
		})
		while trail_points.size() > 14:
			trail_points.pop_front()
	_decay_trail(delta)


func _decay_trail(delta: float) -> void:
	var kept: Array[Dictionary] = []
	for point in trail_points:
		point["age"] = float(point["age"]) + delta
		if float(point["age"]) < 0.20:
			kept.append(point)
	trail_points = kept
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
		var width := (0.14 + 0.18 * (1.0 - t)) * (1.0 - t * 0.3)
		var alpha := (1.0 - t) * 0.34
		var base := Palette.GOLD if trail_rush else Palette.FOAM
		var color := base.lerp(accent, t * 0.55)
		color.a = alpha
		trail_mesh.surface_set_color(color)
		trail_mesh.surface_add_vertex(pos + side * width)
		trail_mesh.surface_set_color(color)
		trail_mesh.surface_add_vertex(pos - side * width)
	trail_mesh.surface_end()


func _animate_dead(delta: float) -> void:
	death_time += delta
	visual.rotation.x = minf(visual.rotation.x + delta * 4.5, 1.65)
	visual.rotation.z = sin(death_time * 6.0) * 0.28
	visual.position.y = maxf(visual.position.y - delta * 1.8, -0.4)
	visual.scale = visual.scale.lerp(Vector3(0.9, 0.9, 0.9), delta * 2.0)


func die(kind: String = "hit") -> void:
	if not alive:
		return
	alive = false
	grounded = false
	steer_input = 0.0
	invincible = 0.0
	visual.visible = true
	steer_velocity = 0.0
	carve = 0.0
	dive = false
	sliding = false
	death_time = 0.0
	aura.visible = false
	shadow.visible = false
	light.light_energy = 0.4
	if spray != null:
		spray.emitting = false
	died.emit(kind)


func hitbox() -> Dictionary:
	return {
		"x": position.x,
		"y": y,
		"z": position.z,
		"half_w": HALF_WIDTH,
		"top": SLIDE_HEIGHT if sliding else HEIGHT,
	}
