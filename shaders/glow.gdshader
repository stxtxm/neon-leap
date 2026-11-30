shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(0.3, 1.0, 1.0, 1.0);
uniform float strength = 0.6;
uniform float power = 2.4;

void vertex() {
	// Billboard : le quad regarde toujours la caméra en conservant son échelle.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = clamp(length(p), 0.0, 1.0);
	float a = pow(1.0 - d, power);
	ALBEDO = tint.rgb;
	ALPHA = a * strength * tint.a;
}
