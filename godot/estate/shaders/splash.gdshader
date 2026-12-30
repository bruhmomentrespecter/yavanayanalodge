shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Little crowns where drops land. INSTANCE_CUSTOM: age from 0 to 1, size.
global uniform vec3 horizon;

varying float age;

void vertex() {
	age = INSTANCE_CUSTOM.x;
	vec4 at = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	at.xy += VERTEX.xy * (0.05 + 0.09 * age) * INSTANCE_CUSTOM.y;
	POSITION = age < 1.0 ? PROJECTION_MATRIX * at : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = p.y * 2.2 - 0.9;
	ALBEDO = horizon * 1.35 + 0.03;
	ALPHA = smoothstep(0.22, 0.0, abs(length(p) - 0.35 - 0.5 * age)) * step(-1.2, -p.y) * (1.0 - age) * 0.5;
}
