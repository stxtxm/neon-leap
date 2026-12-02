shader_type canvas_item;
render_mode blend_mix, unshaded;

uniform float vignette_amount = 0.30;
uniform float grain_amount = 0.05;
uniform vec4 paper_tint : source_color = vec4(0.55, 0.42, 0.30, 1.0);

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
	float vig = smoothstep(0.42, 0.95, d);
	// Grain de papier façon crayon : bruit stable à l'écran.
	float grain = hash21(floor(uv * vec2(1920.0, 1080.0)));
	COLOR = vec4(paper_tint.rgb, vig * vignette_amount + grain * grain_amount);
}
