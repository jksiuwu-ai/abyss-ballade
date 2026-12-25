shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Realistic PBR floor driven by CC0 ambientCG texture sets (albedo / normal / roughness / AO).
// Sampled in tile-local XZ so scrolling arena tiles repeat seamlessly (uv_freq chosen so the
// texture period divides the 9.2u tile length). Modes: 0 lane, 1 centre runner (polished),
// 2 apron, 4 terrace top, 5 deep under-plane.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float floor_mode : hint_range(0.0, 5.0) = 0.0;
uniform float night_mix : hint_range(0.0, 1.0) = 0.0;
uniform float uv_freq = 0.2173913;
uniform vec2 uv_offset = vec2(0.0, 0.0);
uniform vec3 tint = vec3(1.0, 1.0, 1.0);
uniform float tint_strength : hint_range(0.0, 1.0) = 0.6;
uniform float brightness : hint_range(0.2, 3.0) = 1.0;
uniform float saturation : hint_range(0.0, 2.0) = 1.0;
uniform float contrast : hint_range(0.5, 2.0) = 1.0;
uniform float rough_mul : hint_range(0.05, 2.0) = 1.0;
uniform float rough_add : hint_range(-0.5, 0.5) = 0.0;
uniform float rough_min : hint_range(0.0, 1.0) = 0.08;
uniform float normal_strength : hint_range(0.0, 3.0) = 1.0;
uniform float specular_amount : hint_range(0.0, 1.0) = 0.45;
uniform float metallic_amount : hint_range(0.0, 1.0) = 0.0;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.85;
uniform float night_gloss_add : hint_range(0.0, 0.3) = 0.04;

varying vec2 v_floor;
varying vec3 v_t;
varying vec3 v_b;
varying vec3 v_n;

void vertex() {
	v_floor = VERTEX.xz;
	v_t = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	v_b = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
	v_n = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

void fragment() {
	if (floor_mode > 4.5) {
		// Deep under-plane: dark matte backdrop.
		ALBEDO = vec3(0.012, 0.011, 0.022);
		ROUGHNESS = 1.0;
		METALLIC = 0.0;
		SPECULAR = 0.1;
	} else {
		vec2 uv = v_floor * uv_freq + uv_offset;
		vec3 alb = texture(albedo_tex, uv).rgb;
		vec3 nm = texture(normal_tex, uv).rgb;
		float rgh = texture(rough_tex, uv).r;
		float ao = texture(ao_tex, uv).r;

		// Theme hue grade (tint is a luminance-normalised colour multiplier) + gentle contrast/saturation.
		alb = mix(alb, alb * tint, tint_strength);
		float g = luma(alb);
		alb = mix(vec3(g), alb, saturation);
		alb = max((alb - vec3(0.42)) * contrast + vec3(0.42), vec3(0.0));
		alb *= brightness;
		alb = mix(alb, alb * vec3(0.82, 0.88, 1.08), night_mix * 0.35);

		rgh = clamp(rgh * rough_mul + rough_add - night_mix * night_gloss_add, rough_min, 1.0);

		// Analytic tangent frame for the flat XZ floor (robust without mesh tangents in GL Compatibility).
		vec2 nxy = (nm.xy * 2.0 - 1.0) * normal_strength;
		float nz = sqrt(max(1.0 - dot(nxy, nxy) * 0.55, 0.08));
		NORMAL = normalize(v_t * nxy.x + v_b * nxy.y + v_n * nz);

		ALBEDO = alb * mix(1.0, ao, 0.6);
		ROUGHNESS = rgh;
		METALLIC = metallic_amount;
		SPECULAR = specular_amount;
		AO = mix(1.0, ao, ao_strength);
		AO_LIGHT_AFFECT = 0.35;
	}
}
