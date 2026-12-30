#include "res://estate/estate_light.gdshaderinc"

uniform sampler2D albedo_map : source_color, repeat_enable, filter_linear_mipmap, hint_default_white;
uniform sampler2D normal_map : repeat_enable, filter_linear_mipmap, hint_default_white;
uniform sampler2D emissive_map : source_color, repeat_enable, filter_linear_mipmap, hint_default_white;
uniform vec3 tint = vec3(1.0);
uniform vec3 emissive = vec3(0.0);
uniform vec3 horizon = vec3(0.45, 0.5, 0.52);
uniform float normal_scale = 0.0;   // 0: no normal map
uniform float metal = 0.0;
uniform float wet = 0.0;
uniform float moss = 0.0;
uniform float sway = 0.0;
uniform float leaf = 0.0;
uniform float cut = 0.5;

varying vec3 w_pos;
varying vec3 w_nor;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nor = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	VERTEX.x += sway * 0.03 * sin(TIME * 1.3 + w_pos.x * 1.7 + w_pos.y);
	VERTEX.y += sway * 0.02 * sin(TIME * 1.7 + w_pos.z * 2.1);
}

void fragment() {
#ifdef LOW
	// the mirror camera stands below the water: what is down there with it must not block its view
	if (w_pos.y < water_y + 0.001 && CAMERA_POSITION_WORLD.y < water_y) {
		discard;
	}
#endif
	vec4 tex = texture(albedo_map, UV);
#ifdef CUTOUT
	if (tex.a < cut) {
		discard;
	}
#endif
	vec3 n = normalize(w_nor);
	if (leaf < 0.5 && !FRONT_FACING) {
		n = -n;
	}
	if (normal_scale > 0.0) {
		vec3 px = dFdx(w_pos);
		vec3 py = dFdy(w_pos);
		vec2 tx = dFdx(UV);
		vec2 ty = dFdy(UV);
		vec3 qx = cross(py, n);
		vec3 qy = cross(n, px);
		vec3 t = qx * tx.x + qy * ty.x;
		vec3 b = qx * tx.y + qy * ty.y;
		float size = max(dot(t, t), dot(b, b));
		float s = size > 0.0 ? inversesqrt(size) * sign(dot(px, qx)) : 0.0;
		vec3 m = texture(normal_map, UV).xyz * 2.0 - 1.0;
		n = normalize((t * m.x + b * m.y) * s * normal_scale + n * m.z);
	}
	vec3 c = tex.rgb * tint * COLOR.rgb * COLOR.rgb;
	vec4 bk = bake_at(w_pos, n);
	float under = bk.b * step(w_pos.y, bk.a * 10.0);
	vec3 shine = emissive * texture(emissive_map, UV).rgb;
	if (wet + moss > 0.0) {
		float broad = 0.5 + 0.5 * sin(w_pos.x * 1.7 + sin(w_pos.z * 1.3) * 1.4) * sin(w_pos.z * 2.1 + sin(w_pos.x * 0.9) * 1.7);
		float fine = 0.5 + 0.5 * sin(w_pos.x * 9.0 + sin(w_pos.z * 7.0 + w_pos.y * 5.0) * 2.0) * sin(w_pos.z * 11.0 + w_pos.y * 8.0);
		float w = wet * mix(1.0, smoothstep(0.3, 0.95, bk.r), under) * (0.5 + 0.5 * broad) * max(n.y, 0.25);
		c *= 1.0 - 0.42 * w;
		vec3 v = normalize(CAMERA_POSITION_WORLD - w_pos);
		shine += horizon * w * 0.34 * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0);
		float mo = moss * smoothstep(0.35, 0.85, n.y + 0.55 * (broad * 0.6 + fine * 0.4) - 0.25) * (1.0 - under);
		c = mix(c, vec3(0.085, 0.125, 0.03) * (0.55 + 0.7 * fine), mo * 0.85);
	}
	ALBEDO = c * light_at(w_pos, n, bk) * PI_INV * (1.0 - 0.5 * metal) + shine;
}
