extends RefCounted
## Profil de la vague et sol de jeu.
##
## - PROFILE / height_at / slope_at / tilt_at : la face et la lèvre de la
##   vague, utilisées par le mur décoratif en arrière-plan.
## - ground_at(d, t) : la houle qui roule sous le surfeur. Elle VOYAGE vers
##   lui à WAVE_SPEED m/s — le même décalage temporel est appliqué par le
##   shader eau (TIME) pour que CPU et GPU restent synchronisés.
## - dir : sens de défilement du run (+1 = vers -z, -1 = vers +z), choisi
##   aléatoirement par secteur dans main.gd.

const PROFILE := [
	Vector2(-15.0, -2.75),
	Vector2(-10.0, -1.75),
	Vector2(-6.5, -1.05),
	Vector2(-3.5, -0.50),
	Vector2(0.0, 0.05),
	Vector2(1.5, 0.58),
	Vector2(2.9, 1.25),
	Vector2(3.6, 1.95),
	Vector2(4.2, 2.75),
	Vector2(4.7, 3.65),
	Vector2(4.8, 4.60),
	Vector2(4.4, 5.45),
	Vector2(3.7, 6.10),
	Vector2(2.9, 6.45),
	Vector2(2.3, 6.40),
	Vector2(2.0, 6.25),
]

const TRACK_X_MIN := -15.0
const TRACK_X_MAX := 3.0
const PLAY_X_MIN := -7.0
const PLAY_X_MAX := 7.0

## Vitesse de propagation de la houle vers le surfeur (m/s).
const WAVE_SPEED := 2.6


static func _raw(d: float) -> float:
	return 1.15 * sin(d * 0.045) \
		+ 0.60 * sin(d * 0.11 + 1.3) \
		+ 0.35 * sin(d * 0.21 + 4.0)


## Hauteur du sol à la distance `d` et au temps `t` (secondes de course).
## La houle avance vers le surfeur : la phase glisse à WAVE_SPEED.
static func ground_at(d: float, t: float = 0.0) -> float:
	return _raw(d - t * WAVE_SPEED)


## Pente du sol (d(ground)/dd) — identique à t constant.
static func ground_slope_at(d: float, t: float = 0.0) -> float:
	var e := 0.35
	return (ground_at(d + e, t) - ground_at(d - e, t)) / (2.0 * e)


## Hauteur de la face à la position latérale `x` (décor de la lèvre).
static func height_at(x: float) -> float:
	var first: Vector2 = PROFILE[0]
	if x <= first.x:
		return first.y
	for i in PROFILE.size() - 1:
		var a: Vector2 = PROFILE[i]
		var b: Vector2 = PROFILE[i + 1]
		if x <= b.x:
			var t := (x - a.x) / maxf(b.x - a.x, 0.0001)
			return lerpf(a.y, b.y, t)
	var last: Vector2 = PROFILE[PROFILE.size() - 1]
	return last.y


static func slope_at(x: float) -> float:
	var first: Vector2 = PROFILE[0]
	if x <= first.x:
		return 0.0
	for i in PROFILE.size() - 1:
		var a: Vector2 = PROFILE[i]
		var b: Vector2 = PROFILE[i + 1]
		if x <= b.x:
			return (b.y - a.y) / maxf(b.x - a.x, 0.0001)
	return 0.0


static func tilt_at(x: float) -> float:
	return atan(slope_at(x))
