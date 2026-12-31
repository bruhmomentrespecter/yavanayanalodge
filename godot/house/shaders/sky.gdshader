shader_type sky;

#include "res://house/shaders/noise.gdshaderinc"

global uniform vec3 zenith;
global uniform vec3 horizon;
global uniform vec3 sun_disc;
global uniform float night;

uniform sampler2D photo : repeat_enable, filter_linear;   // brightness of a photographed overcast sky, as a square root of its half
uniform vec3 room_light = vec3(1.0, 0.98, 0.96);   // what metal and polish on models of your own reflect: the light of the room, not the sky
uniform vec3 sun_dir = vec3(-0.7366, 0.4977, 0.4579);

void sky() {
	vec3 d = EYEDIR;
	if (AT_CUBEMAP_PASS) {
		COLOR = room_light * (0.8 + 0.45 * d.y + 0.25 * sin(d.x * 5.0 + 1.0) * cos(d.z * 4.0));
	} else {
		float y = max(d.y, 0.0);
		float l = textureLod(photo, vec2(atan(d.z, d.x) * 0.15915494 + 0.5, 0.5 - asin(clamp(d.y, -1.0, 1.0)) * 0.31830989), 0.0).r;
		l = 2.0 * l * l;
		vec3 c = mix(horizon, zenith, pow(clamp(y * 1.2, 0.0, 1.0), 0.7)) * mix(1.0, clamp(pow(l, 1.5), 0.35, 1.7), smoothstep(0.0, 0.22, y));
		float s = max(dot(d, sun_dir), 0.0);
		c += sun_disc * (0.32 * pow(s, 7.0) + night * 0.5 * smoothstep(0.998, 0.9996, s));
		if (night > 0.01) {
			vec2 g = vec2(atan(d.z, d.x) * 70.0, d.y * 90.0);
			c += step(0.985, hash2(floor(g))) * smoothstep(0.35, 0.0, length(fract(g) - 0.5)) * night * smoothstep(0.05, 0.3, y) * (1.0 - smoothstep(0.3, 0.75, clouds(d.xz / (y + 0.28) * 1.1)));
		}
		COLOR = c;
	}
}
