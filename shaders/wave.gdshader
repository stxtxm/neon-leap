shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 deep_color : source_color = vec3(0.008, 0.09, 0.14);
uniform vec3 mid_color : source_color = vec3(0.03, 0.38, 0.46);
uniform vec3 crest_color : source_color = vec3(0.18, 0.82, 0.78);
uniform vec3 foam_color : source_color = vec3(0.86, 1.0, 1.0);
uniform vec3 rim_color : source_color = vec3(0.39, 0.96, 0.90);
uniform vec3 sun_color : source_color = vec3(1.0, 0.78, 0.48);
uniform float foam_amount = 0.65;
uniform float flow_speed = 0.45;

varying vec2 v_uv;
varying vec3 v_world;

void vertex() {
	v_uv = UV;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float height = smoothstep(0.1, 0.95, UV.x);
	VERTEX.y += sin(v_world.z * 0.11 + TIME * flow_speed * 2.0) * 0.38 * height;
	VERTEX.x += sin(v_world.z * 0.07 - TIME * flow_speed * 1.4) * 0.24 * height;
}

void fragment() {
	float height = clamp(v_uv.x, 0.0, 1.0);
	vec3 col = mix(deep_color, mid_color, smoothstep(0.0, 0.55, height));
	col = mix(col, crest_color, smoothstep(0.55, 0.92, height));

	float streak = sin(v_uv.y * 42.0 + v_uv.x * 10.0 - TIME * flow_speed * 4.5
		+ sin(v_uv.y * 13.0) * 2.2) * 0.5 + 0.5;
	float foam = smoothstep(0.62, 0.95, streak)
		* smoothstep(0.5, 0.97, height) * foam_amount;
	foam += smoothstep(0.9, 1.0, height) * 0.45;
	col = mix(col, foam_color, clamp(foam, 0.0, 0.9));

	float rim = smoothstep(0.955, 1.0, height);
	col += rim_color * rim * 0.35;
	col += sun_color * pow(smoothstep(0.72, 1.0, height), 2.0) * 0.12;

	ALBEDO = col;
	EMISSION = col * 0.22 + rim_color * rim * 0.10;
}
