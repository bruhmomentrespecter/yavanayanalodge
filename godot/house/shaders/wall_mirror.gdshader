shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

// The dark mirror in the show room.
uniform sampler2D mirror : source_color, repeat_disable, filter_linear, hint_default_black;
uniform float mirror_on = 1.0;

void fragment() {
	ALBEDO = texture(mirror, vec2(1.0 - UV.x, UV.y)).rgb * vec3(0.62, 0.64, 0.8) * mirror_on + vec3(0.002, 0.002, 0.006);
}
