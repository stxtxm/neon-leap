shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 line_color : source_color = vec4(0.2, 0.95, 1.0, 1.0);
uniform float strength = 0.5;
uniform bool use_lanes = true;
uniform bool use_grid = false;
uniform float rows = 4.0;
uniform float scroll_speed = 0.25;
uniform float grid_count = 60.0;
uniform float line_width = 0.03;
uniform float fade_near = 10.0;
uniform float fade_far = 90.0;

varying float v_dist;

float grid_line(float coord, float count, float width) {
	float f = fract(coord * count);
	float d = min(f, 1.0 - f) / count;
	return 1.0 - smoothstep(0.0, width, d);
}

void vertex() {
	v_dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float lines = 0.0;
	if (use_lanes) {
		lines += (1.0 - smoothstep(0.0, 0.012, abs(UV.x - 1.0 / 3.0))) * 0.55;
		lines += (1.0 - smoothstep(0.0, 0.012, abs(UV.x - 2.0 / 3.0))) * 0.55;
		lines += (1.0 - smoothstep(0.0, 0.006, abs(UV.x))) * 0.8;
		lines += (1.0 - smoothstep(0.0, 0.006, abs(UV.x - 1.0))) * 0.8;
	}
	if (use_grid) {
		lines += grid_line(UV.x, grid_count, line_width) * 0.55;
		lines += grid_line(UV.y, grid_count, line_width) * 0.55;
	}
	float moving = fract(UV.y * rows - TIME * scroll_speed);
	float cross_line = 1.0 - smoothstep(0.0, 0.035, min(moving, 1.0 - moving));
	lines += cross_line * 0.4;

	float fade = 1.0 - smoothstep(fade_near, fade_far, v_dist);
	float pulse = 0.85 + 0.15 * sin(TIME * 1.6 + UV.y * 8.0);
	ALBEDO = line_color.rgb;
	ALPHA = clamp(lines, 0.0, 1.0) * strength * fade * pulse;
}
