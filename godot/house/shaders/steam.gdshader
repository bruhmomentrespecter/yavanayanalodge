shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Soft puffs that rise from the pool. INSTANCE_CUSTOM.x tells one from another.
global uniform float lamp_k;
global uniform float day_k;

varying float strength;

void vertex() {
	float s = INSTANCE_CUSTOM.x;
	float t = fract(TIME * 0.045 * (0.6 + s) + s * 7.0);
	vec4 seen = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + vec3(sin(TIME * 0.2 + s * 30.0) * 0.4, t * 2.3, 0.0), 1.0);
	strength = sin(t * 3.1416) * smoothstep(0.6, 2.4, -seen.z);
	seen.xy += VERTEX.xy * (1.4 + t * 1.8) * 0.78;
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = vec3(0.75, 0.82, 0.84) * (0.12 + 0.45 * day_k) + vec3(1.0, 0.6, 0.3) * 0.22 * lamp_k;
	ALPHA = strength * 0.1 * pow(max(0.0, 1.0 - d), 1.6);
}
