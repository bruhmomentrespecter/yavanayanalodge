// The estate's light, by the same rules as on the web page: sky and ground light through the light map, lantern glow, a little sun, the two
// lamps nearest to you, and the special light of the show room, the shrine and the lower level. The engine only adds the fog.
// Everything is unshaded, so the phone has no lights to work out. What changes with time and weather is global: see project.godot.

const float PI_INV = 0.31830989;

global uniform vec3 sky_light;
global uniform vec3 ground_light;
global uniform vec3 sun_light;
global uniform vec3 lamp;
global uniform vec3 horizon;
global uniform float day_in;
global uniform vec3 spot_a;
global uniform vec3 spot_b;
global uniform vec3 spot_a_color;
global uniform vec3 spot_b_color;
global uniform vec3 spot_c;          // two more, on a PC only
global uniform vec3 spot_d;
global uniform vec3 spot_c_color;
global uniform vec3 spot_d_color;

uniform sampler2D bake : repeat_disable, filter_linear;
uniform vec4 bake_rect = vec4(-30.0, -44.0, 72.0, 62.0);   // corner x, z and size, in metres
uniform vec3 sun_dir = vec3(-0.7366, 0.4977, 0.4579);
uniform vec3 shrine = vec3(-2.6, -0.378, -36.1);

// r daylight, g lantern light, b under a roof, a its height
vec4 bake_at(vec3 at) {
	return texture(bake, (at.xz - bake_rect.xy) / bake_rect.zw);
}

vec3 spot_at(vec3 at, vec3 n, vec3 from, vec3 color) {
	vec3 l = from - at;
	float d = max(length(l), 0.01);
	float edge = clamp(1.0 - pow(d / 6.5, 4.0), 0.0, 1.0);
	return color * max(dot(n, l / d), 0.0) * pow(d, -1.7) * edge * edge;
}

// the shine of that lamp on something smooth
vec3 gleam_at(vec3 at, vec3 n, vec3 v, float dull, vec3 from, vec3 color) {
	vec3 l = from - at;
	float d = max(length(l), 0.01);
	l /= d;
	vec3 h = normalize(l + v);
	float edge = clamp(1.0 - pow(d / 6.5, 4.0), 0.0, 1.0);
	float a = dull * dull;
	float nh = max(dot(n, h), 0.0);
	float k = nh * nh * (a * a - 1.0) + 1.0;
	float f = 0.04 + 0.96 * pow(1.0 - max(dot(v, h), 0.0), 5.0);
	return color * max(dot(n, l), 0.0) * pow(d, -1.7) * edge * edge * f * a * a / (12.566 * k * k * mix(1.0, max(dot(n, v), 0.1), 0.5));
}

vec3 show_color(vec3 at) {
	float w = TIME * 0.22;
	float a = 0.5 + 0.5 * sin(w);
	float b = 0.5 + 0.5 * sin(w + 2.2);
	return 3.0 * mix(vec3(0.42 + 0.16 * a, 0.4 - 0.06 * a, 0.95), vec3(0.82 + 0.16 * b, 0.36, 0.8 - 0.1 * b), smoothstep(-0.8, 0.8, sin(at.x * 0.75 + at.z * 0.45 - 0.6)));
}

vec3 light_at(vec3 at, vec3 n) {
	vec4 bk = bake_at(at + n * 0.34);
	float roof_y = bk.a * 10.0;
	float inside = bk.b * (1.0 - smoothstep(roof_y, roof_y + 0.25, at.y));
	float up = clamp(at.y / max(roof_y, 0.1), 0.0, 1.0);
	float open = mix(bk.r, 1.0, max(bk.b, smoothstep(3.5, 6.5, at.y)));
	vec3 e = mix(ground_light, sky_light, 0.5 * n.y + 0.5) * mix(open, (0.13 + bk.r * (1.0 - 0.4 * up)) * day_in, inside);
	// show room and its back room
	vec3 sp = at + n * 0.12;
	float show = step(0.2, sp.x) * step(sp.x, 7.3) * step(0.0, sp.z) * step(-0.2, sp.y) * step(sp.z, 11.9);
	if (sp.z > 8.5) {   // the back room lies over the stairs, and its middle is open to the attic
		float side = abs(sp.x - 3.6);
		show *= step(side > 1.15 ? -0.2 : (sp.z < 10.95 ? 0.5 : 1.36), sp.y) * step(sp.y, max(3.1, sp.z < 10.85 ? 4.42 - 0.417 * side : 0.0));
	} else {
		show *= step(sp.y, 3.1);
	}
	vec3 glow = lamp;
	float more = 1.0;
	if (show > 0.5) {
		e *= 0.25;
		glow = show_color(sp);
		more += 1.6 * exp(-max(sp.y, 0.0) * 2.6) + 1.1 * exp(-max(3.0 - sp.y, 0.0) * 3.0) + 1.3 * exp(-abs(length(sp.xz - vec2(3.75, 6.1)) - 1.45) * 1.8) * exp(-max(sp.y, 0.0) * 3.0);
	}
	e += glow * bk.g * 4.0 * more * (0.8 + 0.2 * n.y) * (1.0 - smoothstep(4.0, 9.0, at.y));
	// candles in the shrine
	if (at.z < -33.0 && abs(at.x - shrine.x) < 3.0) {
		vec3 c = shrine + vec3(0.0, 1.25, 0.42) - at;
		float d = dot(c, c);
		e += lamp * (0.25 + 0.75 * max(dot(n, normalize(c)), 0.0)) * 1.3 / (0.45 + d) * (1.0 - smoothstep(4.0, 9.0, d));
	}
	// lower level: stage light, gallery candles, bedside candles
	if (at.z < 8.46 && at.z > -21.0 && at.x > -8.0 && at.x < 15.0 && (at.y < -3.2 || (at.x > 2.4 && at.x < 4.8 && at.z > 1.0 && at.y < -0.35))) {
		vec3 dp = at + n * 0.05 - vec3(3.6, -13.2, -9.2);
		float da = mod(atan(dp.z, dp.x) - 1.5707963 + 0.2617994, 0.5235988) - 0.2617994;
		float rr = length(dp.xz);
		float u = abs(rr * sin(da));
		float v = rr * cos(da);
		float h = mod(dp.y + 0.04, 3.2);
		float room = smoothstep(6.93, 6.99, v);
		vec3 ld = vec3(0.0, 3.6, 0.0) - dp;
		vec3 c = vec3(1.0, 0.4, 0.34) * (0.35 + 0.65 * max(dot(n, normalize(ld)), 0.0)) * 24.0 / (7.0 + dot(ld, ld)) * (1.0 - 0.9 * room);
		float q = v * 0.268 - u;
		c += vec3(1.0, 0.56, 0.24) * 0.62 / (0.4 + q * q + (v - 6.55) * (v - 6.55) + (h - 1.85) * (h - 1.85)) * (1.0 - room);
		c += room * vec3(1.0, 0.5, 0.27) * (1.5 / (0.75 + (u - 1.35) * (u - 1.35) + (v - 9.65) * (v - 9.65) + (h - 0.95) * (h - 0.95)) + 0.12);
		if (at.z > 0.95) {
			c = vec3(1.0, 0.55, 0.26) * (0.3 + 0.3 * pow(0.5 + 0.5 * cos((at.z - 6.7) * 2.1), 2.0));
		}
		e = c * vec3(2.5, 2.9, 3.1) * (0.82 + 0.18 * n.y) + vec3(0.16, 0.115, 0.12);
	} else {
		e += sun_light * max(dot(n, sun_dir), 0.0) * (1.0 - inside) * open;
	}
	e += spot_at(at, n, spot_a, spot_a_color) + spot_at(at, n, spot_b, spot_b_color);
	if (spot_c_color.r + spot_d_color.r > 0.0) {
		e += spot_at(at, n, spot_c, spot_c_color) + spot_at(at, n, spot_d, spot_d_color);
	}
	return e;
}
