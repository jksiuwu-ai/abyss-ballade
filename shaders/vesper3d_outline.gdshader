shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled;

// Inverted-hull outline for VESPER 3D (assigned as next_pass on the cel materials).
uniform vec4 outline_color : source_color = vec4(0.085, 0.052, 0.135, 1.0);
uniform float outline_width = 0.0065;

void vertex() {
	VERTEX += normalize(NORMAL) * outline_width;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
