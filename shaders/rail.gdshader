shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 rail_color : source_color = vec4(0.2, 0.95, 1.0, 1.0);
uniform float strength = 0.8;
uniform float fade_far = 110.0;
uniform float flow = 0.55;

varying float v_dist;

void vertex() {
	v_dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float bottom = pow(clamp(1.0 - UV.y, 0.0, 1.0), 2.0);
	float top = pow(clamp(UV.y, 0.0, 1.0), 6.0) * 0.5;
	float chevron = 1.0 - smoothstep(0.02, 0.12, abs(fract(UV.x * 1.4 - TIME * flow + UV.y * 0.55) - 0.5));
	float scan = 0.7 + 0.3 * sin(TIME * 2.0 + UV.x * 24.0);
	float fade = 1.0 - smoothstep(fade_far * 0.45, fade_far, v_dist);
	ALBEDO = rail_color.rgb;
	ALPHA = (bottom * 0.28 + top * 0.22 + chevron * 0.1) * scan * strength * fade;
}
