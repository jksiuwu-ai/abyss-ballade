shader_type canvas_item;
render_mode unshaded;

// Original HUD overlay: dark pixel-dithered vignette, red damage pulse and low-health warning.
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float low_hp : hint_range(0.0, 1.0) = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(1.0, 0.86);
	float d = length(p);
	float checker = mod(floor(FRAGCOORD.x / 2.0) + floor(FRAGCOORD.y / 2.0), 2.0);

	// dark corners with a chunky 2px dither band
	float vig = smoothstep(0.36, 0.80, d) * 0.68;
	float band = smoothstep(0.30, 0.60, d) * (1.0 - smoothstep(0.46, 0.70, d));
	vig += band * mix(0.05, 0.14, checker);
	vig = clamp(vig, 0.0, 0.86);

	vec3 dark = vec3(0.016, 0.014, 0.052);
	float red_amt = clamp(hit_flash * 0.9 + low_hp * (0.24 + 0.14 * pulse), 0.0, 1.0);
	float red_edge = smoothstep(0.24, 0.72, d) * red_amt;
	vec3 red = mix(vec3(0.95, 0.10, 0.24), vec3(1.0, 0.45, 0.22), pulse * 0.35);
	vec3 col = mix(dark, red, clamp(red_edge * 1.3, 0.0, 1.0));
	float alpha = max(vig, red_edge);

	// faint horizontal pixel scanlines, only near the edges
	alpha += step(0.5, checker) * smoothstep(0.42, 0.78, d) * 0.035;
	COLOR = vec4(col, clamp(alpha, 0.0, 0.92));
}
