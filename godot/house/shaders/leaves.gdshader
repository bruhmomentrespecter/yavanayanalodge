shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// Leaves that drift down over the garden.
global uniform float day_k;

varying float turn;

void vertex() {
	float s = INSTANCE_CUSTOM.x;
	float t = fract(TIME * 0.035 * (0.7 + s) + s * 13.0);
	vec3 at = MODEL_MATRIX[3].xyz;
	at.y = 5.5 - t * 6.0;
	at.x += sin(TIME * 0.8 + s * 40.0) * 0.7 + t * 2.0;
	at.z += cos(TIME * 0.6 + s * 20.0) * 0.5;
	turn = TIME * (1.0 + s) * 2.0 + s * 9.0;
	vec4 seen = VIEW_MATRIX * vec4(at, 1.0);
	seen.xy += VERTEX.xy * 0.094;
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	vec2 p = UV - 0.5;
	float c = cos(turn);
	float s = sin(turn);
	p = vec2(c * p.x + s * p.y, c * p.y - s * p.x);
	if (abs(p.y) * 2.6 > 0.42 - abs(p.x) * 0.85) {
		discard;
	}
	ALBEDO = vec3(0.3, 0.2, 0.07) * (0.08 + day_k);
}
