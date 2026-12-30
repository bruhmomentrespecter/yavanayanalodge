shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

// Mist lying in the valley, in level sheets.
#include "res://estate/shaders/noise.gdshaderinc"

global uniform vec3 horizon;
global uniform vec3 sun_disc;

uniform float grain = 0.01;
uniform float o = 0.0;

varying vec3 w_pos;

void vertex() {
	w_pos = VERTEX;
}

void fragment() {
	float n = clouds(w_pos.xz * grain + o + vec2(TIME * 0.012, TIME * 0.004));
	float d = length(w_pos.xz);
	ALBEDO = horizon * (0.72 + 0.5 * n) + sun_disc * 0.05 * n;
	ALPHA = smoothstep(0.3, 0.66, n) * 0.9 * smoothstep(20.0, 70.0, d) * (1.0 - smoothstep(300.0, 460.0, d));
}
