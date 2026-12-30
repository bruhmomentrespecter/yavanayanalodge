shader_type sky;

uniform vec3 zenith = vec3(0.26, 0.31, 0.34);
uniform vec3 horizon = vec3(0.45, 0.5, 0.52);

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

void sky() {
	float y = max(EYEDIR.y, 0.0);
	vec3 c = mix(horizon, zenith, pow(clamp(y * 1.5, 0.0, 1.0), 0.6));
	vec2 p = EYEDIR.xz / (y + 0.28) * 1.1;
	float cloud = noise2(p) * 0.55 + noise2(p * 2.03 + 7.0) * 0.3 + noise2(p * 4.1 + 21.0) * 0.15;
	c *= 0.8 + 0.42 * cloud;
	COLOR = mix(c, horizon * 1.12, smoothstep(0.35, 0.75, cloud) * smoothstep(0.02, 0.3, y) * 0.6);
}
