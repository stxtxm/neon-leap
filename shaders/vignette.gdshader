shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform float vignette_amount = 0.62;
uniform float scan_amount = 0.035;
uniform float warmth = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	c.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float d = length(c);
	float vig = smoothstep(0.34, 0.92, d);
	float scan = 0.5 + 0.5 * sin(uv.y * 840.0);
	vec3 col = mix(vec3(0.012, 0.006, 0.028), vec3(0.11, 0.02, 0.09), warmth);
	COLOR = vec4(col, vig * vignette_amount + scan * scan_amount);
}
