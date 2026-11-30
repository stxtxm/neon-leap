extends RefCounted
## Palette et fabriques de matériaux partagées par le monde 3D.

const VOID := Color("#03121c")
const INK := Color("#fff6e8")
const MUTED := Color("#b8d8dc")
const DIM := Color("#6f9399")
const CYAN := Color("#5ffbf1")
const MAGENTA := Color("#ff6b8a")
const GOLD := Color("#ffd27a")
const ORANGE := Color("#ff9a5c")
const LILAC := Color("#b6a7ff")
const MINT := Color("#8dffd0")
const FOAM := Color("#eafcff")
const DEEP := Color("#042531")

const ACCENTS := [CYAN, MAGENTA, GOLD, MINT]

const GLOW_SHADER := preload("res://shaders/glow.gdshader")

static var _glow_cache: Dictionary = {}


static func accent_for(sector: int) -> Color:
	return ACCENTS[sector % ACCENTS.size()]


static func standard(albedo: Color, emission: Color = Color.BLACK,
		emission_energy: float = 0.0, metallic: float = 0.2,
		roughness: float = 0.5) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = roughness
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


static func neon(albedo: Color, emission_energy: float = 2.4) -> StandardMaterial3D:
	var mat := standard(albedo, albedo, emission_energy, 0.1, 0.3)
	return mat


static func glass(color: Color, alpha: float = 0.28) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.2
	return mat


static func glow_material(color: Color, strength: float = 0.6,
		power: float = 2.4) -> ShaderMaterial:
	var key := "%s|%.2f|%.2f" % [color.to_html(true), strength, power]
	if _glow_cache.has(key):
		return _glow_cache[key]
	var mat := ShaderMaterial.new()
	mat.shader = GLOW_SHADER
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("strength", strength)
	mat.set_shader_parameter("power", power)
	_glow_cache[key] = mat
	return mat
