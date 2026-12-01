extends RefCounted
## Profil de la vague, partagé par la face jouable (track.gd) et la lèvre qui se
## referme derrière (world.gd). Une seule courbe évite la couture entre les deux
## surfaces et donne une pente réelle au carving.
##
## (x, hauteur) du large vers la lèvre : creux profond à gauche, face qui monte
## vers la droite, puis lèvre qui retombe vers la caméra.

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


## Hauteur de la face à la position latérale `x`.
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
