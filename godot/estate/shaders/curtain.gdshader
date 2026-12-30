shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Mist standing in the woods beyond the garden wall. UV.x runs along it in metres.
#include "res://estate/shaders/noise.gdshaderinc"

global uniform vec3 horizon;

uniform float al = 0.6;
uniform float o = 0.0;
uniform float len = 100.0;

varying float near;

void vertex() {
	near = smoothstep(4.0, 16.0, -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z);
}

void fragment() {
	float n = clouds(vec2(UV.x * 0.085 + TIME * 0.022 + o, UV.y * 1.5 - TIME * 0.012));
	float a = smoothstep(0.05, 0.3, UV.y) * (1.0 - smoothstep(0.22, 1.0, UV.y + (0.5 - n) * 0.9));
	ALBEDO = horizon * (0.94 + 0.16 * n);
	ALPHA = a * al * near * smoothstep(0.0, 14.0, UV.x) * smoothstep(0.0, 14.0, len - UV.x) * smoothstep(0.18, 0.62, n + 0.12);
}
