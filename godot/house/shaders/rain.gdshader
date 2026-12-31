shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Streaks in a box that follows you; none under a roof. INSTANCE_CUSTOM holds four random numbers.
global uniform vec3 horizon;

uniform sampler2D bake : repeat_disable, filter_linear;
uniform vec4 bake_rect = vec4(-30.0, -44.0, 72.0, 62.0);
uniform vec3 shrine = vec3(-2.6, -0.378, -36.1);
uniform vec3 eye;
uniform float fallen = 0.0;   // metres since the rain began
uniform float len = 0.3;
uniform float strength = 0.3;
uniform vec2 slant;

varying float seen;
varying float along;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float side = VERTEX.x * 2.0;
	along = VERTEX.y + 0.5;
	float away = step(0.45, seed.w);
	vec3 room = mix(vec3(11.0, 9.0, 11.0), vec3(38.0, 16.0, 38.0), away);
	vec3 d = normalize(vec3(slant.x, -1.0, slant.y));
	vec3 p = seed.xyz * room + d * fallen * (0.85 + 0.3 * fract(seed.w * 7.0));
	p = mod(p - eye + room * 0.5, room) - room * 0.5 + eye;
	vec4 c = textureLod(bake, (p.xz - bake_rect.xy) / bake_rect.zw, 0.0);
	float hid = max(step(0.35, c.b) * step(p.y, c.a * 10.0 + 0.4), step(abs(p.x - shrine.x), 1.4) * step(abs(p.z - shrine.z), 1.25) * step(p.y, 2.0));
	float r = length(p - eye);
	p += normalize(cross(d, p - eye)) * side * max(0.0022, r * 0.00085) - d * along * len * (1.0 + away * 0.6);
	seen = (1.0 - hid) * smoothstep(0.35, 1.4, r) * (1.0 - smoothstep(0.36, 0.5, r / room.x));
	POSITION = seen > 0.0 ? PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0) : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	ALBEDO = horizon * 1.35 + 0.03;
	ALPHA = strength * seen * smoothstep(1.0, 0.35, along) * smoothstep(0.0, 0.12, along);
}
