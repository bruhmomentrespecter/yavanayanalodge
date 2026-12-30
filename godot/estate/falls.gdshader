shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

#include "res://estate/estate_light.gdshaderinc"

uniform float offset = 0.0;
uniform float lamp_k = 1.0;
uniform float day_k = 1.0;

void fragment() {
	float x = UV.x;
	float y = 1.0 - UV.y;
	float s = noise2(vec2(x * 42.0 + offset * 90.0, y * 1.6 - TIME * 1.5)) * 0.6 + noise2(vec2(x * 110.0 + offset * 50.0, y * 4.0 - TIME * 3.6)) * 0.5;
	float broad = noise2(vec2(x * 7.0 + offset * 20.0, y * 1.1 - TIME * 0.9));
	float edge = smoothstep(0.0, 0.05, x) * smoothstep(1.0, 0.95, x);
	edge *= smoothstep(0.02, 0.22, min(x, 1.0 - x) + noise2(vec2(x * 20.0, y * 5.0 - TIME * 4.0)) * 0.2 - 0.06 * y);
	float a = smoothstep(0.42, 1.0, s + y * 0.12 + (broad - 0.5) * 0.7) * 0.78 + 0.05;
	a = mix(a, min(1.0, a + 0.4), smoothstep(0.86, 1.0, y) * noise2(vec2(x * 30.0, TIME * 5.0)));
	ALBEDO = mix(vec3(0.34, 0.52, 0.56), vec3(0.95, 1.0, 1.0), smoothstep(0.3, 0.9, s)) * (0.1 + 0.5 * day_k) + vec3(1.0, 0.62, 0.3) * lamp_k * 0.13 * s;
	ALPHA = clamp(a * edge, 0.0, 1.0);
}
