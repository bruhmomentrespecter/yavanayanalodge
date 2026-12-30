shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// The violet beam over the stage.
void fragment() {
	float f = abs(dot(normalize(NORMAL), VIEW));
	float b = 0.5 + 0.5 * sin(TIME * 0.22 + 2.2);
	float a = f * f * mix(0.015, 0.13, UV.y * UV.y);
	ALBEDO = 3.0 * vec3(0.82 + 0.16 * b, 0.36, 0.8 - 0.1 * b) * a;
	ALPHA = a;
}
