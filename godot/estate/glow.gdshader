shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

// Lanterns, candles, flames: their own light only.
uniform sampler2D albedo_map : source_color, repeat_enable, filter_linear_mipmap, hint_default_white;
uniform vec3 tint = vec3(1.0);

void fragment() {
	ALBEDO = texture(albedo_map, UV).rgb * tint * COLOR.rgb * COLOR.rgb;
}
