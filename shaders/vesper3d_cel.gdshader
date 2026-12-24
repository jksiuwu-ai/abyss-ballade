shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

// VESPER 3D cel shader — renderer-agnostic (Forward+ / Mobile / GL Compatibility).
// Lighting is computed manually from world-space normals with three fixed stylised lights:
// a key light from upper-left-front (camera side), a cool fill, and a violet/pink back rim.
// Vertex COLOR carries the authored layered colour gradients from the Blender pipeline.

uniform float emission_strength : hint_range(0.0, 4.0) = 0.0;
uniform float emissive_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float spec_strength : hint_range(0.0, 2.0) = 0.2;
uniform float spec_shininess : hint_range(2.0, 128.0) = 28.0;
uniform float rim_strength : hint_range(0.0, 2.0) = 0.35;
uniform float rim_power : hint_range(0.5, 8.0) = 2.4;
uniform vec3 rim_tint = vec3(0.55, 0.40, 0.95);
uniform vec3 shadow_tint = vec3(0.66, 0.62, 0.86);
uniform float shade_bias : hint_range(-1.0, 1.0) = 0.0;
uniform float shadow_floor : hint_range(0.0, 1.0) = 0.0;
uniform float debug_linear = 0.0;
uniform float brightness = 1.0;
uniform float hair_sheen : hint_range(0.0, 1.0) = 0.0;
uniform float decode_vertex_linear = 1.0;

vec3 srgb_to_linear3(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}
vec3 linear_to_srgb3(vec3 c) {
	c = clamp(c, 0.0, 1.0);
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

void fragment() {
	// Camera-relative stylised lighting (view-space): the key light sits upper-left in front of
	// the camera, so the character reads cleanly from any aim direction / camera angle.
	vec3 n = normalize(NORMAL);
	vec3 vdir = vec3(0.0, 0.0, 1.0);
	vec3 L1 = normalize(vec3(-0.38, 0.62, 0.70));   // key: upper-left, camera side
	vec3 L2 = normalize(vec3(0.65, 0.15, 0.45));    // fill: lower-right
	vec3 Lr = normalize(vec3(0.18, 0.45, -0.85));   // rim: behind the silhouette

	// Godot linearises glTF COLOR_0 (which already stores our linear Blender vertex colours),
	// so re-encode first to recover the authored linear values.
	vec3 base = COLOR.rgb;
	if (decode_vertex_linear > 0.5) {
		base = linear_to_srgb3(base);
	}
	if (debug_linear > 0.5) {
		base = srgb_to_linear3(base);
	}

	float ndl = dot(n, L1) + shade_bias;
	// 3-step anime banding: crisp terminator + brighter highlight step
	float lit = smoothstep(-0.42, -0.10, ndl);
	float hi = smoothstep(0.26, 0.52, ndl);
	float band = max(clamp(lit * 0.72 + hi * 0.28, 0.0, 1.0), shadow_floor);
	float fill = clamp(dot(n, L2) * 0.5 + 0.5, 0.0, 1.0);

	vec3 shade_col = base * shadow_tint;
	vec3 col = mix(shade_col, base, lit);
	col += base * 0.055 * hi;
	col += base * 0.05 * fill * (1.0 - lit);

	// rim light
	float ndv = clamp(dot(n, vdir), 0.0, 1.0);
	float rim_mask = pow(1.0 - ndv, rim_power);
	float rim_lit = smoothstep(-0.45, 0.45, dot(n, Lr));
	col += rim_tint * rim_strength * rim_mask * (0.28 + 0.72 * rim_lit);

	// crisp toon specular
	vec3 h = normalize(L1 + vdir);
	float sp = pow(max(dot(n, h), 0.0), spec_shininess);
	col += vec3(1.0, 0.95, 1.0) * spec_strength * smoothstep(0.28, 0.62, sp);

	// anisotropic-style "angel ring" sheen for hair: a view-shifting highlight band broken into strands
	if (hair_sheen > 0.001) {
		vec3 h_up = normalize(vdir + vec3(0.0, 0.62, 0.0));
		float dring = dot(n, h_up);
		float ring = smoothstep(0.70, 0.80, dring) * (1.0 - smoothstep(0.88, 0.965, dring));
		float streak = 0.60 + 0.40 * sin(n.x * 47.0 + n.y * 23.0 + n.z * 11.0);
		float strand_flow = 0.55 + 0.45 * smoothstep(-0.2, 0.7, n.y);
		col += vec3(0.46, 0.40, 0.68) * hair_sheen * ring * streak * strand_flow;
	}

	// self-lit materials (orb / gem / eye sparkle) ? keep saturation, add only a small halo term
	if (emission_strength > 0.001) {
		float pulse = 1.0 + emissive_pulse * sin(TIME * 3.6);
		vec3 em = base * (0.95 + emission_strength * 0.74 * pulse);
		em += vec3(1.0, 0.38, 1.0) * rim_mask * emission_strength * 0.30 * pulse;
		em += vec3(1.0, 0.90, 1.0) * pow(max(dot(n, h), 0.0), 30.0) * 0.12 * emission_strength * pulse;
		col = mix(col, em, clamp(emission_strength, 0.0, 1.0));
	}

	// overall material gain + hue-preserving highlight roll-off (keeps skin / whites below the
	// scene's HDR glow threshold so the character never blooms into flat white or colour-shifts)
	col *= brightness;
	float peak = max(max(col.r, col.g), col.b);
	if (peak > 0.86) {
		float rolled = 0.86 + (peak - 0.86) / (1.0 + (peak - 0.86) * 4.0);
		rolled = min(rolled, 1.0);
		col *= rolled / peak;
	}
	ALBEDO = col;
}
