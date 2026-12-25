shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Realistic PBR inlaid enamel / brass relief for FloorInlays + FixedFloorInlays.
// Vertex colours carry the ornament colours (brass / theme enamel); CC0 metal maps add
// brushed grain and roughness variation. No pixel textures.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float night_mix : hint_range(0.0, 1.0) = 0.0;
uniform float metallic_amount : hint_range(0.0, 1.0) = 0.82;
uniform float rough_min : hint_range(0.0, 1.0) = 0.14;
uniform float uv_scale = 1.6;
uniform float emission_strength : hint_range(0.0, 0.5) = 0.035;

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

void fragment() {
	vec3 vc = COLOR.rgb;
	vec2 uv = UV * uv_scale;
	vec3 tex = texture(albedo_tex, uv).rgb;
	float g = luma(tex);
	float r = texture(rough_tex, uv).r;
	vec3 col = vc * (0.66 + g * 0.80);
	col = mix(vc, col, 0.58);
	col = mix(col, col * vec3(0.84, 0.90, 1.06), night_mix * 0.30);
	ALBEDO = col;
	ROUGHNESS = clamp(r * 0.48 + 0.10, rough_min, 0.85);
	METALLIC = metallic_amount;
	SPECULAR = 0.5;
	EMISSION = col * emission_strength * (0.7 + night_mix * 0.8 + 0.15 * g);
}
