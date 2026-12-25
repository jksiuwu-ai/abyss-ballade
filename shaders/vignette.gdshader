shader_type canvas_item;
render_mode unshaded;

// Original HUD overlay: dark pixel-dithered vignette, red damage pulse and low-health warning.
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float low_hp : hint_range(0.0, 1.0) = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform float depth : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(1.0, 0.86);
	float d = length(p);
	float checker = mod(floor(FRAGCOORD.x / 2.0) + floor(FRAGCOORD.y / 2.0), 2.0);

	// dark corners with a chunky 2px dither band
	float vig = smoothstep(0.36, 0.80, d) * 0.68;
	float band = smoothstep(0.30, 0.60, d) * (1.0 - smoothstep(0.46, 0.70, d));
	vig += band * mix(0.05, 0.14, checker);
	vig = clamp(vig, 0.0, 0.86);
	// As the run deepens, corners close in slightly and shift from indigo to abyssal violet-black.
	vig = clamp(vig + depth * 0.14 * smoothstep(0.30, 0.86, d), 0.0, 0.90);

	vec3 dark = mix(vec3(0.016, 0.014, 0.052), vec3(0.010, 0.007, 0.040), depth);
	dark = mix(dark, vec3(0.085, 0.035, 0.155), smoothstep(0.55, 1.0, d) * depth * 0.65);
	float border = smoothstep(0.80, 0.99, max(abs(UV.x * 2.0 - 1.0), abs(UV.y * 2.0 - 1.0)));
	float edge_band = smoothstep(0.72, 0.98, border);
	float red_amt = clamp(hit_flash * 0.9 + low_hp * (0.42 + 0.34 * pulse), 0.0, 1.0);
	float red_edge = max(smoothstep(0.20, 0.70, d), edge_band * (0.88 + 0.12 * pulse)) * red_amt;
	vec3 red = mix(vec3(0.95, 0.10, 0.24), vec3(1.0, 0.45, 0.22), pulse * 0.35);
	vec3 col = mix(dark, red, clamp(red_edge * 1.3, 0.0, 1.0));
	float alpha = max(vig, red_edge);

	// faint horizontal pixel scanlines, stronger while low-HP warning pulses
	alpha += step(0.5, checker) * smoothstep(0.42, 0.78, d) * (0.035 + low_hp * 0.060 * pulse);
	alpha += low_hp * smoothstep(0.90, 1.0, border) * (0.16 + 0.12 * pulse);
	COLOR = vec4(col, clamp(alpha, 0.0, 0.92));
}
