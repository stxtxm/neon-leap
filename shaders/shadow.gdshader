shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 shadow_color : source_color = vec4(0.0, 0.0, 0.0, 0.48);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = pow(clamp(1.0 - length(p), 0.0, 1.0), 1.8);
	ALBEDO = shadow_color.rgb;
	ALPHA = a * shadow_color.a;
}
