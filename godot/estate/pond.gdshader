shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

#include "res://estate/estate_light.gdshaderinc"

uniform vec3 zenith = vec3(0.26, 0.31, 0.34);
uniform vec3 horizon = vec3(0.45, 0.5, 0.52);

varying vec3 w_pos;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = w_pos.xz * 0.8;
	float t = TIME * 0.7;
	vec2 n = vec2(noise2(p * 2.2 + t * 0.35), noise2(p * 2.2 + vec2(40.0, 9.0) - t * 0.3)) - 0.5;
	vec3 up = normalize(vec3(n.x * 0.2, 1.0, n.y * 0.2));
	vec3 v = normalize(CAMERA_POSITION_WORLD - w_pos);
	vec3 r = reflect(-v, up);
	float f = pow(1.0 - max(dot(v, up), 0.0), 3.0);
	vec3 s = mix(horizon, zenith, clamp(r.y * 1.3, 0.0, 1.0));
	float trees = smoothstep(0.3, 0.75, noise2(vec2(atan(r.z, r.x) * 3.0, r.y * 2.0) * 2.0 + n * 0.5)) * (1.0 - smoothstep(0.3, 0.7, r.y));
	s = mix(s * 0.7, vec3(0.09, 0.07, 0.03) * (0.3 + horizon), trees * 0.8);
	ALBEDO = mix(vec3(0.012, 0.035, 0.028) * (0.4 + horizon), s, 0.2 + 0.75 * f);
}
