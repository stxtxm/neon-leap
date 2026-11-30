shader_type canvas_item;
render_mode blend_add, unshaded;

uniform float intensity = 0.0;
uniform vec4 tint : source_color = vec4(0.35, 1.0, 1.0, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	c.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float d = length(c);
	float angle = atan(c.y, c.x) / 6.28318 + 0.5;
	float lane = floor(angle * 56.0);
	float rnd = hash21(vec2(lane, 7.0));
	float present = step(0.62, rnd);
	float band = smoothstep(0.26, 0.55, d) * (1.0 - smoothstep(0.58, 0.9, d));
	float dash = 0.5 + 0.5 * sin(d * 120.0 - TIME * 14.0 + rnd * 31.0);
	float a = present * band * dash * intensity;
	COLOR = vec4(tint.rgb * a, a);
}
