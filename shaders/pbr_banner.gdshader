shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Realistic cloth banner: CC0 woven fabric albedo + swallow-tail cutout + gold trim + diamond sigil.
// UV 0..1 across the cloth quad (v=0 top, v=1 bottom).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 cloth_color : source_color = vec4(0.20, 0.55, 0.55, 1.0);
uniform vec4 trim_color : source_color = vec4(0.85, 0.66, 0.30, 1.0);
uniform vec4 dark_color : source_color = vec4(0.06, 0.10, 0.16, 1.0);
uniform float emission_strength : hint_range(0.0, 1.0) = 0.22;
uniform float night_mix : hint_range(0.0, 1.0) = 0.0;
uniform vec2 weave_scale = vec2(3.0, 5.0);

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

void fragment() {
	vec2 uv = UV;
	// Swallow-tail notch at the bottom.
	if (uv.y > 0.8056 && abs(uv.x - 0.5) < (uv.y - 0.8056) * 2.25) {
		discard;
	}
	vec3 fab = texture(albedo_tex, uv * weave_scale).rgb;
	float g = luma(fab);
	vec3 col = cloth_color.rgb * (0.42 + g * 1.20);
	float bx = min(uv.x, 1.0 - uv.x);
	float by = min(uv.y, 1.0 - uv.y);
	float border = min(bx, by);
	bool is_trim = false;
	float trim_mask = 0.0;
	if (border < 0.055) {
		col = trim_color.rgb * (0.55 + g * 0.9);
		is_trim = true;
		trim_mask = 1.0;
	} else if (abs(border - 0.105) < 0.014) {
		col = mix(col, trim_color.rgb, 0.85);
		is_trim = true;
		trim_mask = 0.8;
	}
	// Central diamond sigil.
	vec2 d = vec2(uv.x - 0.5, (uv.y - 0.44) * 1.12);
	float dia = abs(d.x) + abs(d.y);
	if (dia < 0.145 && dia > 0.095) {
		col = trim_color.rgb * (0.65 + g * 0.6);
		is_trim = true;
	} else if (dia <= 0.095) {
		col = dark_color.rgb * (1.1 + g);
		trim_mask = max(trim_mask, 0.2);
	}
	if (dia < 0.038) {
		col = trim_color.rgb * 1.15;
		is_trim = true;
	}
	// Subtle cloth fold shading from weave luminance.
	col *= 0.86 + 0.28 * g;
	col = mix(col, col * vec3(0.84, 0.90, 1.06), night_mix * 0.30);
	ALBEDO = col;
	ROUGHNESS = is_trim ? 0.55 : 0.88;
	METALLIC = is_trim ? 0.45 : 0.0;
	SPECULAR = 0.4;
	EMISSION = trim_color.rgb * emission_strength * trim_mask;
}
