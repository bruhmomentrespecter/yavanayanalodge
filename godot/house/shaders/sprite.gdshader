shader_type spatial;
render_mode ambient_light_disabled, cull_disabled, shadows_disabled;

// A flat picture of a person, one of many on a sheet, lit like the room.
#include "res://house/shaders/light.gdshaderinc"

uniform sampler2D sheet : source_color, repeat_disable, filter_linear_mipmap;
uniform float lying = 0.0;
uniform vec4 part = vec4(0.0, 0.0, 1.0, 1.0);   // corner and size of the picture on the sheet

varying vec3 w_pos;
varying vec3 w_nor;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nor = (MODEL_MATRIX * vec4(0.0, 0.6, 0.8, 0.0)).xyz;
	if (lying > 0.5) {
		// drawn as if a little nearer, so that the mat never cuts through
		vec4 at = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		vec4 near = PROJECTION_MATRIX * vec4(at.xyz * (1.0 - min(1.1, -0.5 * at.z) / max(0.01, -at.z)), 1.0);
		POSITION = PROJECTION_MATRIX * at;
		POSITION.z = near.z / near.w * POSITION.w;
	} else {
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
}

void fragment() {
	vec4 tex = texture(sheet, part.xy + UV * part.zw);
	if (tex.a < 0.5) {
		discard;
	}
	ALBEDO = tex.rgb;
	EMISSION = tex.rgb * (light_at(w_pos, normalize(w_nor)) * PI_INV + 0.07);
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(w_nor, 0.0)).xyz);
}

#include "res://house/shaders/lamps.gdshaderinc"
