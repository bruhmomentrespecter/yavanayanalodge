shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.5 * smoothstep(1.0, 0.05, length(UV - 0.5) * 2.0);
}
