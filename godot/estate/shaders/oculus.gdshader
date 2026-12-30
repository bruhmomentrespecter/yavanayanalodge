shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

// The round window over the lower hall: light rippling as if through the pool above. UV is metres from its middle.
#include "res://estate/shaders/noise.gdshaderinc"

void fragment() {
	vec2 q = UV * 1.5 + vec2(noise2(UV * 1.3 + TIME * 0.25), noise2(UV * 1.3 - TIME * 0.2 + 9.0)) * 1.6;
	float c = pow(1.0 - abs(2.0 * noise2(q + TIME * 0.12) - 1.0), 5.0) + 0.7 * pow(1.0 - abs(2.0 * noise2(q * 1.9 - TIME * 0.16 + 4.0) - 1.0), 6.0);
	float r = length(UV) / 3.2;
	ALBEDO = mix(vec3(0.015, 0.07, 0.085), vec3(0.2, 0.5, 0.5), c * 0.55) * (1.0 - 0.65 * r * r);
}
