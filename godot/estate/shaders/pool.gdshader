shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

#include "res://estate/shaders/noise.gdshaderinc"

global uniform float lamp_k;
global uniform vec3 horizon;

uniform sampler2D mirror : source_color, repeat_disable, filter_linear, hint_default_black;
uniform float mirror_on = 1.0;
uniform vec2 falls_at = vec2(-2.4, -6.15);

varying vec3 w_pos;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 ripples_at(vec2 p, float t) {
	vec2 slow = vec2(noise2(p * 2.2 + t * 0.35), noise2(p * 2.2 + vec2(40.0, 9.0) - t * 0.3)) - 0.5;
	vec2 fast = vec2(noise2(p * 6.0 + t * 0.8), noise2(p * 6.0 - t * 0.7 + 20.0)) - 0.5;
	return slow * 0.5 + fast * 0.3;
}

void fragment() {
	vec2 n = ripples_at(w_pos.xz, TIME);
	vec2 q = w_pos.xz - falls_at;
	q.x = max(0.0, abs(q.x) - 1.0) * sign(q.x);
	float d = length(q);
	n += (q / (d + 0.05)) * sin(d * 13.0 - TIME * 6.0) * 0.55 * exp(-d * 0.75);
	// a twentieth of the screen for each unit of slope, brought over to the water's own measure
	vec2 off = clamp((dFdx(UV) * VIEWPORT_SIZE.x * n.x + dFdy(UV) * VIEWPORT_SIZE.y * n.y) * 0.05, vec2(-0.12), vec2(0.12));
	vec3 r = mix(horizon * 0.25, texture(mirror, vec2(1.0 - UV.x - off.x, UV.y + off.y)).rgb, mirror_on);
	vec3 v = normalize(CAMERA_POSITION_WORLD - w_pos);
	float f = pow(1.0 - max(dot(v, normalize(vec3(n.x * 0.35, 1.0, n.y * 0.35))), 0.0), 3.0);
	vec3 c = mix(vec3(0.006, 0.02, 0.022) + r * 0.12, r * vec3(0.86, 0.95, 0.97), 0.3 + 0.66 * f);
	float foam = smoothstep(0.95, 0.05, d) * smoothstep(0.35, 0.75, noise2(w_pos.xz * 9.0 + vec2(0.0, -TIME * 2.0)) + 0.25 * exp(-d * 3.0));
	ALBEDO = c + foam * (0.1 + 0.16 * lamp_k) * vec3(0.9, 1.0, 1.0);
}
