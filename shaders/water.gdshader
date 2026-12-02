shader_type spatial;
render_mode unshaded, cull_disabled;

// Eau partagée par la face jouable et la lèvre de la vague. La couleur suit la
// hauteur réelle du monde, l'écume descend la face et le soleil accroche la
// normale du mesh (glitter + frésnel chaud).

uniform vec3 deep_color : source_color = vec3(0.012, 0.13, 0.18);
uniform vec3 mid_color : source_color = vec3(0.04, 0.42, 0.48);
uniform vec3 crest_color : source_color = vec3(0.30, 0.92, 0.86);
uniform vec3 foam_color : source_color = vec3(0.92, 1.0, 1.0);
uniform vec3 sun_color : source_color = vec3(1.0, 0.80, 0.52);
uniform vec3 accent_color : source_color = vec3(0.37, 0.96, 0.90);
uniform float height_low = -2.4;
uniform float height_high = 1.4;
uniform float flow_speed = 0.6;
uniform float foam_amount = 0.4;
uniform float crest_from = 0.6;
uniform float crest_span = 1.6;
uniform float sun_power = 1.0;
uniform float opacity = 1.0;
uniform bool flat_mode = false;
// Sens de défilement du run (+1 = vers -z, -1 = vers +z) et vitesse de
// propagation de la houle vers le surfeur — doit matcher Wave.ground_at().
uniform float wave_dir = 1.0;
uniform float wave_speed = 2.6;

varying vec3 v_world;
varying vec3 v_normal_world;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Houle de surf le long de la course : STRICTEMENT identique à
// Wave.ground_at(d, t) dans scripts/wave.gd — le CPU et le GPU doivent placer
// le sol au même endroit. d = distance parcourue, décalée par le temps.
float ground_wave(float d) {
	return 1.15 * sin(d * 0.045)
		+ 0.60 * sin(d * 0.11 + 1.3)
		+ 0.35 * sin(d * 0.21 + 4.0);
}

void vertex() {
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = 0.0;
	if (!flat_mode) {
		// d_monde = -z * wave_dir ; la houle avance vers le surfeur à
		// wave_speed m/s, comme Wave.ground_at(d, t) côté CPU.
		float d = -wpos.z * wave_dir - TIME * wave_speed;
		wave = ground_wave(d);
		VERTEX.y += wave;
	}
	v_world = wpos + vec3(0.0, wave, 0.0);
	v_normal_world = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Petite houle : la surface respire sans décrocher le surfeur.
	float swell = sin(wpos.z * wave_dir * 0.42 - TIME * 0.85 + wpos.x * 0.2);
	VERTEX.y += swell * 0.045;
}

void fragment() {
	float t = TIME * flow_speed;
	float h = v_world.y;
	// Loin de la caméra, on coupe le détail fin pour éviter le moiré.
	float dist = length(CAMERA_POSITION_WORLD - v_world);
	float detail = 1.0 - smoothstep(25.0, 110.0, dist);

	float depth = smoothstep(height_low, height_high, h);
	float band = sin(v_world.z * 0.34 + v_world.x * 0.16 - t * 1.3) * 0.5 + 0.5;
	float fine = sin(v_world.z * 1.15 + v_world.x * 0.55 - t * 2.6) * 0.5 + 0.5;
	if (flat_mode) {
		depth = clamp(0.26 + band * 0.42 + fine * 0.16 * detail, 0.0, 1.0);
	}

	vec3 col = mix(deep_color, mid_color, depth);
	col = mix(col, crest_color, smoothstep(0.72, 1.0, depth) * 0.40);

	// Écume : traînées qui glissent vers l'arrière, puis lèvre qui blanchit.
	float streaks = sin(v_world.z * 0.28 + v_world.x * 0.10 - t * 1.6
		+ sin(v_world.x * 0.55) * 1.2) * 0.5 + 0.5;
	streaks = smoothstep(0.60, 1.0, streaks) * detail;
	float foam;
	if (flat_mode) {
		foam = streaks * foam_amount;
	} else {
		foam = streaks * foam_amount * smoothstep(-0.6, 1.0, h);
	}
	foam += smoothstep(crest_from, crest_from + crest_span, h) * (0.70 + 0.30 * streaks);
	col = mix(col, foam_color, clamp(foam, 0.0, 0.88));

	// Soleil bas devant la vague : reflet chaud et glitter brisé.
	vec3 N = normalize(v_normal_world);
	vec3 V = normalize(CAMERA_POSITION_WORLD - v_world);
	vec3 L = normalize(vec3(-0.06, 0.16, -1.0));
	float fres = pow(1.0 - clamp(dot(N, V), 0.0, 1.0), 3.0);
	vec2 cell = floor(vec2(v_world.z + t * 1.6, v_world.x) * 5.0);
	float sparkle = hash12(cell) * 0.7 + 0.3;
	float spec = pow(max(dot(reflect(-L, N), V), 0.0), 420.0);
	float sheen = pow(max(dot(reflect(-L, N), V), 0.0), 10.0) * 0.08;
	float glint = spec * sparkle * 2.4 * detail;
	col += sun_color * (fres * 0.14 + glint + sheen) * sun_power;
	col += accent_color * fres * 0.08;

	ALBEDO = col;
	EMISSION = col * 0.14 + sun_color * glint * 0.5 * sun_power;
	ALPHA = opacity;
}
