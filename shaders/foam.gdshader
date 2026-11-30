shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 foam_color : source_color = vec4(0.82, 1.0, 1.0, 1.0);
uniform float strength = 0.5;
uniform float flow = 2.2;
uniform float dashes = 1.0;

void fragment() {
	float dash = sin(UV.y * 90.0 - TIME * flow + sin(UV.x * 6.0) * 2.0) * 0.5 + 0.5;
	dash = mix(1.0, smoothstep(0.3, 0.8, dash), dashes);
	float feather = smoothstep(0.0, 0.22, UV.x) * smoothstep(0.0, 0.22, 1.0 - UV.x);
	float pulse = 0.8 + 0.2 * sin(TIME * 1.4 + UV.y * 5.0);
	ALBEDO = foam_color.rgb;
	ALPHA = (0.18 + dash * 0.45) * feather * strength * pulse * foam_color.a;
}
