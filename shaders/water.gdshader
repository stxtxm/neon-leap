shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 deep_color : source_color = vec3(0.008, 0.10, 0.15);
uniform vec3 shallow_color : source_color = vec3(0.04, 0.52, 0.60);
uniform vec3 foam_color : source_color = vec3(0.85, 1.0, 1.0);
uniform vec3 sun_color : source_color = vec3(1.0, 0.80, 0.50);
uniform vec3 accent_color : source_color = vec3(0.39, 0.96, 0.90);
uniform float flow_speed = 0.7;
uniform float foam_amount = 0.35;
uniform float wave_strength = 0.07;
uniform bool use_edges = true;
uniform float opacity = 1.0;

varying vec3 v_world;
varying vec2 v_uv;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_uv = UV;
	float swell = sin(v_world.z * 0.55 - TIME * 1.25 + v_world.x * 0.35);
	VERTEX.y += swell * wave_strength;
}

void fragment() {
	float t = TIME * flow_speed;
	float band = sin(v_world.z * 0.85 - t * 2.0 + sin(v_world.x * 0.22) * 3.0) * 0.5 + 0.5;
	float fine = sin(v_world.z * 4.0 + v_world.x * 1.6 - t * 3.4) * 0.5 + 0.5;
	float depth = band * 0.6 + fine * 0.25 + 0.15;
	vec3 col = mix(deep_color, shallow_color, depth);

	float foam = smoothstep(0.62, 0.95, band * 0.75 + fine * 0.45) * foam_amount;
	if (use_edges) {
		float edge = smoothstep(0.43, 0.5, abs(v_uv.x - 0.5));
		foam += edge * 0.55;
	}
	col = mix(col, foam_color, clamp(foam, 0.0, 0.85));

	float sparkle = pow(smoothstep(0.86, 1.0, band * fine), 3.0);
	col += sun_color * sparkle * 0.32;
	col += accent_color * smoothstep(0.45, 0.0, abs(v_uv.x - 0.5)) * 0.03;

	ALBEDO = col;
	EMISSION = col * 0.20 + sun_color * sparkle * 0.12;
	ALPHA = opacity;
}
