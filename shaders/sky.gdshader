shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.018, 0.008, 0.075);
uniform vec3 horizon_color : source_color = vec3(0.98, 0.28, 0.55);
uniform vec3 deep_color : source_color = vec3(0.015, 0.008, 0.045);
uniform vec3 sun_color : source_color = vec3(1.0, 0.68, 0.35);
uniform vec3 aurora_color : source_color = vec3(0.24, 0.95, 1.0);
uniform float star_amount = 1.0;

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = dir.y;

	// Dégradé vertical : indigo profond vers un horizon rose brûlé.
	vec3 col = mix(horizon_color, zenith_color, smoothstep(-0.02, 0.62, h));
	col = mix(col, deep_color, smoothstep(0.01, -0.4, h));

	// Halo d'horizon et brume atmosphérique.
	float haze = exp(-abs(h - 0.015) * 16.0);
	col += horizon_color * haze * 0.16;
	col += vec3(0.34, 0.12, 0.55) * exp(-abs(h + 0.08) * 7.0) * 0.1;

	// Soleil rétro : disque chaud, halo large, bandes horizontales.
	vec3 sun_dir = normalize(vec3(0.0, 0.155, -1.0));
	float mu = dot(dir, sun_dir);
	float disc = smoothstep(0.9962, 0.9972, mu);
	float stripe = smoothstep(0.28, 0.52, fract((h + 0.4) * 92.0));
	float stripes_on = smoothstep(0.02, 0.15, h);
	float banded = mix(1.0, stripe, stripes_on);
	float glow = pow(max(mu, 0.0), 240.0) * 0.9 + pow(max(mu, 0.0), 10.0) * 0.16;
	col += sun_color * (disc * banded * 1.5 + glow);

	// Ciel étoilé.
	vec3 star_cell = floor(dir * 280.0);
	float star = smoothstep(0.9965, 1.0, hash13(star_cell)) * star_amount;
	float twinkle = 0.55 + 0.45 * sin(TIME * 2.2 + hash13(star_cell + 9.1) * 30.0);
	float star_fade = smoothstep(0.01, 0.32, h);
	col += vec3(0.72, 0.84, 1.0) * star * twinkle * star_fade;

	// Aurores discrètes, deux rubans qui respirent.
	float wobble = sin(dir.x * 4.5 + TIME * 0.06) + sin(dir.z * 6.0 - TIME * 0.045);
	float ribbon = smoothstep(0.72, 1.0, wobble * 0.5 + 0.5);
	ribbon *= smoothstep(0.08, 0.38, h) * smoothstep(0.78, 0.4, h);
	col += aurora_color * ribbon * 0.075;

	COLOR = col;
}
