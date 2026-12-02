extends RefCounted
## Profil de la vague, partagé par le décor (world.gd) et le sol jouable.
##
## Deux usages distincts :
## - PROFILE / height_at / slope_at / tilt_at : la face de la vague et sa
##   lèvre, utilisées par le mur décoratif en arrière-plan.
## - ground_at / ground_slope_at : le sol roulable sur lequel le surfeur
##   avance, une houle qui voyage le long de la course. C'est LA fonction de
##   gameplay, partagée par le CPU (runner, obstacles, pièces) et le shader
##   de l'eau (déplacement des vertices) — les deux doivent rester identiques.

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

## Bords de la face construite par les modules de piste.
const TRACK_X_MIN := -15.0
const TRACK_X_MAX := 3.0

## Largeur du ruban de jeu : le surfeur y carve en profondeur (axe x).
const PLAY_X_MIN := -7.0
const PLAY_X_MAX := 7.0


## Hauteur du sol à la distance `d` (mètres parcourus). Roulis de houle :
## une longue houle porteuse + deux oscillations plus courtes pour le relief.
static func ground_at(d: float) -> float:
	return 1.15 * sin(d * 0.045) \
		+ 0.60 * sin(d * 0.11 + 1.3) \
		+ 0.35 * sin(d * 0.21 + 4.0)


## Pente du sol (d(ground)/dd) à la distance `d` — aligne la planche.
static func ground_slope_at(d: float) -> float:
	return 1.15 * 0.045 * cos(d * 0.045) \
		+ 0.60 * 0.11 * cos(d * 0.11 + 1.3) \
		+ 0.35 * 0.21 * cos(d * 0.21 + 4.0)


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


## Pente (dy/dx) de la face à la position latérale `x`.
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


## Angle d'inclinaison de la planche sur la face.
static func tilt_at(x: float) -> float:
	return atan(slope_at(x))
