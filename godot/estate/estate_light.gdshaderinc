// The estate's light, the same as on the web page: sky and ground light through the light map, lantern glow, a little sun, fixed fog by the engine.
// Everything is unshaded, so the phone has no lights to work out. Vertex colours are stored as square roots.

const float PI_INV = 0.31830989;

uniform sampler2D bake : repeat_disable, filter_linear;
uniform vec4 bake_rect = vec4(-30.0, -44.0, 72.0, 62.0);   // corner x, z and size, in metres
uniform vec3 sky_light = vec3(1.4, 1.5, 1.6);
uniform vec3 ground_light = vec3(0.3);
uniform vec3 sun_light = vec3(0.6);
uniform vec3 sun_dir = vec3(-0.74, 0.5, 0.46);
uniform vec3 lamp = vec3(2.4, 1.3, 0.6);
uniform vec3 shrine = vec3(0.0);   // x, floor y, z
uniform float day_in = 1.15;
uniform float water_y = -0.1;

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

// r daylight, g lantern light, b under a roof, a its height
vec4 bake_at(vec3 at, vec3 n) {
	return texture(bake, (at.xz + n.xz * 0.34 - bake_rect.xy) / bake_rect.zw);
}

vec3 light_at(vec3 at, vec3 n, vec4 bk) {
	float roof_y = bk.a * 10.0;
	float inside = bk.b * (1.0 - smoothstep(roof_y, roof_y + 0.25, at.y));
	float up = clamp(at.y / max(roof_y, 0.1), 0.0, 1.0);
	float open = mix(bk.r, 1.0, max(bk.b, smoothstep(3.5, 6.5, at.y)));
	vec3 e = mix(ground_light, sky_light, 0.5 * n.y + 0.5) * mix(open, (0.13 + bk.r * (1.0 - 0.4 * up)) * day_in, inside);
	e += sun_light * max(dot(n, sun_dir), 0.0) * (1.0 - inside) * open;
	e += lamp * bk.g * 4.0 * (0.8 + 0.2 * n.y) * (1.0 - smoothstep(4.0, 9.0, at.y));
	vec3 c = shrine + vec3(0.0, 1.25, 0.42) - at;   // candles in the shrine
	float d = dot(c, c);
	e += lamp * (0.25 + 0.75 * max(dot(n, normalize(c)), 0.0)) * 1.3 / (0.45 + d) * (1.0 - smoothstep(4.0, 9.0, d));
	return e;
}
