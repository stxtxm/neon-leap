extends RefCounted
## Palette « crayon pastel » : tons doux sur papier crème, accents pastel
## visibles mais jamais criards. Partagée par le monde 3D et le HUD.

const VOID := Color("#f6ead8")
const INK := Color("#4a3b30")
const MUTED := Color("#8a7a6c")
const DIM := Color("#b3a494")
const CYAN := Color("#55bdb4")
const MAGENTA := Color("#e87f9f")
const GOLD := Color("#e8a94e")
const ORANGE := Color("#e8906a")
const LILAC := Color("#a48fe0")
const MINT := Color("#6cc493")
const FOAM := Color("#fff8ec")
const DEEP := Color("#35606b")
const PAPER := Color("#fff6e8")
const SKETCH := Color("#7a6a58")

const ACCENTS := [CYAN, MAGENTA, GOLD, MINT]

const GLOW_SHADER := preload("res://shaders/glow.gdshader")

static var _glow_cache: Dictionary = {}


static func accent_for(sector: int) -> Color:
	return ACCENTS[sector % ACCENTS.size()]


static func standard(albedo: Color, emission: Color = Color.BLACK,
		emission_energy: float = 0.0, metallic: float = 0.0,
		roughness: float = 0.85) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = roughness
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


static func neon(albedo: Color, emission_energy: float = 0.9) -> StandardMaterial3D:
	var mat := standard(albedo, albedo, emission_energy, 0.0, 0.55)
	return mat


static func glass(color: Color, alpha: float = 0.3) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.5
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
