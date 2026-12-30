shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

#include "res://estate/shaders/noise.gdshaderinc"

global uniform vec3 zenith;
global uniform vec3 horizon;
global uniform vec3 sun_disc;
global uniform float ripples;

uniform vec3 sun_dir = vec3(-0.7366, 0.4977, 0.4579);

varying vec3 w_pos;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// rings where raindrops land
vec2 drops(vec2 p, float t) {
	vec2 n = vec2(0.0);
	if (ripples <= 0.0) {
		return n;
	}
	for (int i = 0; i < 3; i++) {
		vec2 q = p * (2.1 + float(i) * 0.9) + float(i) * 17.3;
		vec2 c = floor(q);
		vec2 f = fract(q);
		float h = hash2(c + 3.0);
		float k = t * (0.8 + 0.5 * h) + h * 9.0;
		float a = fract(k);
		c += floor(k) * 7.0;
		if (hash2(c + 11.0) > ripples) {
			continue;
		}
		vec2 e = f - 0.5 - 0.3 * (vec2(hash2(c), hash2(c + 5.0)) - 0.5);
		float d = length(e);
		float w = a * 0.36;
		n += e / max(d, 0.001) * sin((d - w) * 60.0) * smoothstep(0.09, 0.0, abs(d - w)) * (1.0 - a);
	}
	return n * 2.2;
}

void fragment() {
	vec2 p = w_pos.xz * 0.8;
	float t = TIME * 0.7;
	vec2 n = (vec2(noise2(p * 2.2 + t * 0.35), noise2(p * 2.2 + vec2(40.0, 9.0) - t * 0.3)) - 0.5) * 0.5;
	n += (vec2(noise2(p * 6.0 + t * 0.8), noise2(p * 6.0 - t * 0.7 + 20.0)) - 0.5) * 0.3 + drops(w_pos.xz, TIME);
	vec3 up = normalize(vec3(n.x * 0.3, 1.0, n.y * 0.3));
	vec3 v = normalize(CAMERA_POSITION_WORLD - w_pos);
	vec3 r = reflect(-v, up);
	float f = pow(1.0 - max(dot(v, up), 0.0), 3.0);
	vec3 s = mix(horizon, zenith, clamp(r.y * 1.3, 0.0, 1.0));
	float trees = smoothstep(0.3, 0.75, clouds(vec2(atan(r.z, r.x) * 3.0, r.y * 2.0) + n * 0.25)) * (1.0 - smoothstep(0.3, 0.7, r.y));
	s = mix(s * 0.7, vec3(0.09, 0.07, 0.03) * (0.3 + horizon), trees * 0.8);
	ALBEDO = mix(vec3(0.012, 0.035, 0.028) * (0.4 + horizon), s, 0.2 + 0.75 * f) + sun_disc * pow(max(dot(r, sun_dir), 0.0), 350.0) * 2.0;
}
