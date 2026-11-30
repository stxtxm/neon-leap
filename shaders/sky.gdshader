shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.012, 0.055, 0.135);
uniform vec3 horizon_color : source_color = vec3(1.0, 0.43, 0.30);
uniform vec3 haze_color : source_color = vec3(0.16, 0.38, 0.42);
uniform vec3 sun_color : source_color = vec3(1.0, 0.78, 0.48);
uniform vec3 accent_color : source_color = vec3(0.39, 0.96, 0.90);
uniform float cloud_amount = 0.55;
uniform float star_amount = 0.2;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.55;
	for (int i = 0; i < 4; i++) {
		value += noise2(p) * amplitude;
		p = p * 2.03 + vec2(11.3, 7.7);
		amplitude *= 0.5;
	}
	return value;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = dir.y;
	float azimuth = atan(dir.x, dir.z);

	// Indigo en altitude, corail brûlé à l'horizon, brume d'embrun en dessous.
	vec3 col = mix(horizon_color, zenith_color, smoothstep(0.0, 0.62, h));
	col = mix(haze_color, col, smoothstep(-0.28, 0.02, h));
	col += horizon_color * exp(-abs(h - 0.015) * 18.0) * 0.24;
	col += accent_color * exp(-abs(h - 0.05) * 22.0) * 0.07
		* smoothstep(-0.4, 0.6, sin(azimuth + 0.8));

	// Soleil bas et large, avec des bandes de fin de journée.
	vec3 sun_dir = normalize(vec3(-0.08, 0.12, -1.0));
	float mu = dot(dir, sun_dir);
	float disc = smoothstep(0.9984, 0.9992, mu);
	float bands = mix(1.0, smoothstep(0.22, 0.55, fract((h + 0.2) * 70.0)),
		smoothstep(0.0, 0.12, h));
	float glow = pow(max(mu, 0.0), 180.0) * 0.85 + pow(max(mu, 0.0), 12.0) * 0.18;
	col += sun_color * (disc * bands * 1.6 + glow);

	// Nuages bas, étirés par le vent.
	vec2 cloud_uv = vec2(azimuth * 2.6, h * 8.0);
	float cloud = fbm(cloud_uv * vec2(1.4, 2.2) + vec2(TIME * 0.008, 0.0));
	cloud = smoothstep(0.55, 0.8, cloud)
		* smoothstep(0.02, 0.12, h)
		* (1.0 - smoothstep(0.22, 0.42, h));
	vec3 cloud_col = mix(vec3(0.55, 0.22, 0.30), vec3(1.0, 0.62, 0.45),
		smoothstep(0.02, 0.2, h));
	col = mix(col, cloud_col, cloud * cloud_amount * 0.55);

	// Quelques étoiles discrètes au-dessus du couchant.
	vec3 cell = floor(dir * 260.0);
	float star = smoothstep(0.997, 1.0, hash21(cell.xy + cell.z));
	col += vec3(0.7, 0.85, 1.0) * star * star_amount * smoothstep(0.35, 0.8, h);

	COLOR = col;
}
