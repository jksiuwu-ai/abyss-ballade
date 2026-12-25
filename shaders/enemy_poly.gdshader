shader_type canvas_item;
// Enemy polygon character shader: subtle top light / bottom shade gradient (by viewport Y),
// tinted rim light and white hit flash. Works on untextured Polygon2D fills using vertex colors.

uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float light_top_y = 24.0;
uniform float light_bottom_y = 505.0;
uniform vec4 top_light_color : source_color = vec4(0.78, 0.92, 1.0, 1.0);
uniform float top_strength : hint_range(0.0, 1.0) = 0.20;
uniform float bottom_shade : hint_range(0.0, 1.0) = 0.22;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 rim_color : source_color = vec4(0.65, 0.9, 1.0, 1.0);
uniform vec4 flash_color : source_color = vec4(1.0, 0.97, 0.90, 1.0);

void fragment() {
	vec4 base = COLOR;
	float g = clamp((FRAGCOORD.y - light_top_y) / max(1.0, light_bottom_y - light_top_y), 0.0, 1.0);
	vec3 c = base.rgb;
	// cel bands: hard two-step toon shading instead of a soft gradient
	float top_band = 1.0 - smoothstep(0.34, 0.38, g);
	float tl = top_band * top_strength;
	c = mix(c, min(c + top_light_color.rgb * 0.55, vec3(1.0)), tl);
	// hard shadow band on the lower part
	float shade_band = smoothstep(0.60, 0.64, g);
	c *= mix(1.0, 1.0 - bottom_shade, shade_band);
	// rim light near the outer edges of the silhouette (screen-space derivative accent)
	if (rim_strength > 0.001) {
		float edge = 1.0 - smoothstep(0.0, 0.35, g);
		c += rim_color.rgb * rim_strength * edge * 0.5;
	}
	// white hit flash
	c = mix(c, flash_color.rgb, clamp(flash, 0.0, 1.0) * 0.92);
	COLOR = vec4(c, base.a);
}
