shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "res://estate/shaders/noise.gdshaderinc"

global uniform vec3 horizon;
global uniform vec3 far_hills;

uniform float k = 0.3;
uniform float b = 0.0;

varying vec3 w_pos;

void vertex() {
	w_pos = VERTEX;
}

void fragment() {
	float t = clouds(vec2(atan(w_pos.z, w_pos.x) * 60.0, w_pos.y * 0.11));
	float m = smoothstep(0.0, 1.0, (b - w_pos.y - t * 10.0) / 75.0);
	ALBEDO = mix(far_hills * (0.65 + 0.6 * t), horizon, clamp(k + m * (1.0 - k), 0.0, 1.0));
}
