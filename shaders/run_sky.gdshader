shader_type sky;
// Procedural run sky: dawn -> golden -> rose dusk -> twilight -> starry abyss.
// One draw call; colours/keyframes are driven by RunAtmosphere (no textures).

uniform float depth : hint_range(0.0, 1.0) = 0.0;
uniform float drift = 0.0;
uniform vec3 zenith_color : source_color = vec3(0.22, 0.42, 0.82);
uniform vec3 horizon_color : source_color = vec3(1.0, 0.78, 0.52);
uniform vec3 ground_color : source_color = vec3(0.16, 0.14, 0.26);
uniform vec3 sun_color : source_color = vec3(1.0, 0.86, 0.60);
uniform vec3 cloud_color : source_color = vec3(1.0, 0.92, 0.82);
uniform vec3 nebula_a : source_color = vec3(0.42, 0.28, 0.86);
uniform vec3 nebula_b : source_color = vec3(0.16, 0.62, 0.86);
uniform vec3 sun_dir = vec3(0.35, 0.72, 0.42);
uniform float star_amount : hint_range(0.0, 1.0) = 0.0;
uniform float nebula_amount : hint_range(0.0, 1.0) = 0.1;
uniform float aurora_amount : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_amount : hint_range(0.0, 1.0) = 0.35;
uniform float sky_brightness : hint_range(0.0, 2.0) = 1.15;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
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
	float v = 0.0;
	float amp = 0.55;
	for (int i = 0; i < 4; i++) {
		v += vnoise(p) * amp;
		p = p * 2.03 + vec2(11.7, 3.1);
		amp *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = clamp(dir.y * 0.5 + 0.5, 0.0, 1.0);
	// Horizon band to zenith gradient.
	vec3 col = mix(ground_color, horizon_color, smoothstep(0.36, 0.515, h));
	col = mix(col, zenith_color, smoothstep(0.515, 0.95, h));
	// Soft dawn haze hugging the horizon (fades late in the run).
	float haze = (1.0 - smoothstep(0.0, 0.55, depth));
	col += horizon_color * 0.22 * haze * exp(-abs(dir.y) * 8.5);

	// Sun / moon disc + halo.
	vec3 sd3 = normalize(sun_dir);
	float sdot = max(dot(dir, sd3), 0.0);
	col += sun_color * (pow(sdot, 12.0) * 0.30 + pow(sdot, 160.0) * 0.85 + smoothstep(0.9993, 0.9998, sdot) * 0.9);

	// Drifting cloud bands (altitude-limited so the ground floor stays clean).
	vec2 cuv = vec2(atan(dir.x, -dir.z) * 1.6 + drift * 0.012, dir.y * 5.2 + 1.5);
	float c1 = fbm(cuv * vec2(1.0, 2.2));
	float c2 = fbm(cuv * vec2(2.1, 3.7) + vec2(4.6, 1.2) + drift * 0.006);
	float cloud_mask = smoothstep(0.48, 0.82, c1 * 0.7 + c2 * 0.4) * smoothstep(0.02, 0.22, dir.y) * (1.0 - smoothstep(0.55, 0.92, dir.y));
	vec3 cloud_lit = cloud_color * (0.72 + 0.5 * pow(max(sdot, 0.0), 3.0));
	col = mix(col, cloud_lit, cloud_mask * cloud_amount * (1.0 - 0.55 * smoothstep(0.55, 1.0, depth)));

	// Stars: sparse hard points + faint dust, only above horizon, fade in with depth.
	if (star_amount > 0.005) {
		vec2 st = dir.xz / max(dir.y + 0.35, 0.12);
		vec2 g = st * 46.0;
		vec2 gi = floor(g);
		vec2 gf = fract(g) - 0.5;
		float rnd = hash21(gi);
		float star = step(0.945, rnd) * smoothstep(0.16, 0.0, length(gf)) * (0.65 + 0.35 * sin(drift * 1.7 + rnd * 40.0));
		float dust = smoothstep(0.55, 0.95, fbm(st * 5.0 + 3.2)) * 0.25;
		col += vec3(0.86, 0.92, 1.0) * (star * 1.25 + dust * 0.35) * star_amount * smoothstep(0.05, 0.35, dir.y);
	}

	// Deep nebula / aurora curtains (upper sky, late run).
	if (nebula_amount > 0.01 || aurora_amount > 0.01) {
		float ang = atan(dir.x, -dir.z);
		float band = sin(ang * 2.2 + dir.y * 5.0 + drift * 0.04 + 0.7);
		float band2 = sin(ang * 3.7 - dir.y * 7.0 - drift * 0.03 + 2.1);
		float neb = smoothstep(0.15, 0.95, 0.5 + 0.5 * band * band2) * smoothstep(0.08, 0.5, dir.y);
		vec3 ncol = mix(nebula_a, nebula_b, 0.5 + 0.5 * sin(ang * 1.4 + dir.y * 3.0 + drift * 0.025));
		col += ncol * neb * nebula_amount * 0.38;
		// Vertical aurora ribbons.
		float aur = smoothstep(0.62, 0.98, 0.5 + 0.5 * sin(ang * 4.5 + dir.y * 9.0 + drift * 0.06)) * smoothstep(0.18, 0.45, dir.y) * (1.0 - smoothstep(0.55, 0.82, dir.y));
		col += mix(vec3(0.24, 0.95, 0.72), vec3(0.36, 0.62, 1.0), 0.5 + 0.5 * sin(ang * 2.8 + drift * 0.03)) * aur * aurora_amount * 0.32;
	}

	COLOR = col * sky_brightness;
}
