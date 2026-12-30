shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Slow banks of fog across the valley's edge and among the trees, and smaller ones round the statue in the wood.
global uniform vec3 horizon;

uniform vec2 drift = vec2(9.0, 0.8);
uniform vec2 size = vec2(13.0, 9.0);
uniform vec2 fade = vec2(7.0, 20.0);
uniform float most = 1.0;

varying float strength;

void vertex() {
	float s = INSTANCE_CUSTOM.x;
	vec3 at = MODEL_MATRIX[3].xyz + vec3(sin(TIME * 0.03 * (0.5 + s) + s * 40.0) * drift.x, sin(TIME * 0.05 + s * 20.0) * drift.y, 0.0);
	vec4 seen = VIEW_MATRIX * vec4(at, 1.0);
	strength = (0.5 + 0.5 * s) * most * smoothstep(fade.x, fade.y, -seen.z);
	seen.xy += VERTEX.xy * (size.x + s * size.y) * 0.78;
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	q.y *= 1.7;
	ALBEDO = horizon;
	ALPHA = strength * 0.42 * pow(max(0.0, 1.0 - length(q)), 1.5);
}
