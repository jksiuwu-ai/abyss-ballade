shader_type canvas_item;
// Additive glow for enemy eyes / weapon core / emblems. Pulse driven from code via intensity.

render_mode blend_add, unshaded;

uniform float intensity = 1.0;

void fragment() {
	vec4 base = COLOR;
	COLOR = vec4(base.rgb * base.a * intensity, 1.0);
}
