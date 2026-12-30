shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://estate/shaders/noise.gdshaderinc"

uniform float o = 0.0;

void fragment() {
	vec2 p = vec2(UV.x * 4.0 + o, UV.y * 2.2 - TIME * 1.7);
	float n = clouds(p) + 0.5 * noise2(p * 3.0);
	float x = abs(UV.x - 0.5) * 2.0;
	float f = smoothstep(0.0, 0.55, n * (1.0 - x * x) - UV.y * 0.95 + 0.08);
	ALBEDO = mix(vec3(1.4, 0.22, 0.02), vec3(2.4, 1.3, 0.35), f) * f;
	ALPHA = f * 0.9;
}
