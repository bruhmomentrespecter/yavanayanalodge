shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

// Lanterns, candles, flames, neon: their own light only.
uniform sampler2D albedo_map : source_color, repeat_enable, filter_linear_mipmap, hint_default_white;
uniform vec3 tint = vec3(1.0);
uniform float flame = 0.0;
uniform float neon = 0.0;   // 1 blue, 2 violet: they drift slowly

void vertex() {
	if (flame > 0.5) {
		// UV holds the height within the flame and the flame's size, the colour's fourth number its own beat
		float p = COLOR.a * TAU;
		float y = max(UV.x - 0.1, 0.0);
		VERTEX.x += UV.y * y * y * (0.1 * sin(TIME * 5.3 + p) + 0.06 * sin(TIME * 11.7 + p * 2.0));
		VERTEX.z += UV.y * y * y * 0.09 * sin(TIME * 6.9 + p * 2.0);
		VERTEX.y += UV.y * y * 0.09 * sin(TIME * 8.3 + p * 3.0);
	}
}

void fragment() {
	vec3 c = tint;
	if (neon > 1.5) {
		float b = 0.5 + 0.5 * sin(TIME * 0.22 + 2.2);
		c = vec3(0.55 + 0.35 * b, 0.05, 1.45);
	} else if (neon > 0.5) {
		float a = 0.5 + 0.5 * sin(TIME * 0.22);
		c = vec3(0.06 + 0.14 * a, 0.24 - 0.1 * a, 1.75);
	}
	ALBEDO = texture(albedo_map, UV).rgb * c * COLOR.rgb * COLOR.rgb;
}
