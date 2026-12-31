#include "res://house/shaders/light.gdshaderinc"

global uniform float sky_k;
global uniform float wetness;

uniform sampler2D albedo_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D normal_map : repeat_enable, filter_linear_mipmap, hint_default_white;
uniform sampler2D emissive_map : source_color, repeat_enable, filter_linear_mipmap, hint_default_white;
uniform vec3 tint = vec3(1.0);
uniform vec3 emissive = vec3(0.0);
uniform float normal_scale = 0.0;   // 0: no normal map
uniform float bump = 0.0;           // or the picture itself says how high things stand
uniform float metal = 0.0;
uniform float wet = 0.0;            // stone that always looks damp
uniform float moss = 0.0;
uniform float sway = 0.0;
uniform float leaf = 0.0;
uniform float gloss = 0.0;          // mirrors a little of the sky
uniform float rough = 1.0;
uniform float cut = 0.5;
instance uniform vec3 shade : source_color = vec3(1.0);   // each thing's own colour, on top; only where the mesh's fourth colour number is 1

varying vec3 w_pos;
varying vec3 w_nor;
#ifdef BOOK
varying vec3 b_pos;
varying vec3 b_nor;
varying vec3 b_size;
varying float b_seed;

float rule(float d, float w) {
	float a = fwidth(d) + 0.00001;
	return (1.0 - smoothstep(w - a * 0.5, w + a * 0.5, abs(d))) * min(1.0, w * 2.5 / a);
}

// bindings drawn on each book: gilt rules, raised bands, title labels, page edges. Volumes of one set match
vec3 binding(vec3 c) {
	vec3 gilt = vec3(0.62, 0.41, 0.13);
	float sx = b_pos.x * b_size.x;
	float tall = b_size.y;
	float y = (b_pos.y + 0.5) * tall;
	float k = floor(b_seed * 4.0);
	float s2 = fract(b_seed * 17.3);
	if (b_nor.z > 0.3) {
		float g = rule(y - 0.012, 0.0011) + rule(y - tall + 0.012, 0.0011);
		float n = k < 2.0 ? 5.0 : 4.0;
		float at = y / tall * n;
		float f = (fract(at + 0.5) - 0.5) * tall / n;
		float mid = step(0.6, at) * step(at, n - 0.6);
		if (k < 3.0) {
			float b = rule(f, 0.0042) * mid;
			c *= 1.0 + b * 0.55 * sign(f) + b * 0.12;
			g += (rule(f - 0.007, 0.0008) + rule(f + 0.007, 0.0008)) * mid * step(0.35, s2);
		} else {
			g += rule(y - tall * 0.2, 0.0016) + rule(y - tall * 0.22, 0.0007) + rule(y - tall * 0.86, 0.0016);
		}
		float ly = y - (k < 2.0 ? 0.7 : 0.66) * tall;
		float lh = tall / n * 0.5 - 0.0075;
		float label = step(0.3, s2) * step(abs(ly), lh) * step(k, 3.0);
		if (label > 0.0) {
			vec3 lb = s2 > 0.72 ? vec3(0.42, 0.34, 0.21) : (s2 > 0.5 ? vec3(0.09, 0.018, 0.014) : vec3(0.014, 0.02, 0.016));
			c = mix(c, lb, 0.92);
			g += rule(abs(ly) - lh + 0.0025, 0.0007);
		}
		float row = floor(ly / 0.0085);
		float rf = fract(ly / 0.0085);
		float ch = floor(sx / 0.0034);
		float hw = b_size.x * (0.2 + 0.13 * fract(sin(row * 7.1 + b_seed * 91.0) * 43.0));
		float ink = step(abs(ly), lh * 0.62) * step(0.28, rf) * step(rf, 0.74) * step(abs(sx), hw) * step(0.24, fract(sin(ch * 12.9 + row * 78.2 + b_seed * 311.0) * 437.5)) * (1.0 - smoothstep(0.001, 0.004, fwidth(sx)));
		c = mix(c, gilt, clamp(g, 0.0, 1.0) * 0.85);
		c = mix(c, label > 0.0 && s2 > 0.72 ? vec3(0.05, 0.03, 0.02) : gilt, ink * 0.8);
		c *= 1.0 - 0.45 * smoothstep(0.4, 0.5, abs(b_pos.x));
	} else if ((abs(b_nor.y) > 0.5 && abs(sx) < b_size.x * 0.5 - 0.003 && b_pos.z < 0.45 && b_pos.z > -0.49) || (b_nor.z < -0.5 && abs(sx) < b_size.x * 0.5 - 0.003)) {
		c = vec3(0.5, 0.41, 0.27) * (0.82 + 0.18 * sin(sx * 3800.0) * (1.0 - smoothstep(0.0004, 0.0012, fwidth(sx))));
	}
	return c;
}
#endif

// how much of the sky a surface gives back: nearly nothing where it is dull, more at a glancing angle where it is smooth
float sky_share(float facing, float dull) {
	vec4 r = dull * vec4(-1.0, -0.0275, -0.572, 0.022) + vec4(1.0, 0.0425, 1.04, -0.04);
	float a = min(r.x * r.x, exp2(-9.28 * facing)) * r.x + r.y;
	return 0.04 * (r.z - 1.04 * a) + 1.04 * a + r.w;
}

void vertex() {
	vec3 size2 = vec3(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), dot(MODEL_MATRIX[1].xyz, MODEL_MATRIX[1].xyz), dot(MODEL_MATRIX[2].xyz, MODEL_MATRIX[2].xyz));
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nor = (MODEL_MATRIX * vec4(NORMAL / size2, 0.0)).xyz;
#ifdef BOOK
	b_pos = VERTEX;
	b_nor = NORMAL;
	b_size = sqrt(size2);
	b_seed = fract(sin(dot(COLOR.rgb, vec3(91.7, 47.3, 13.1)) + b_size.y * 37.0) * 4375.5);
#endif
	VERTEX.x += sway * 0.03 * sin(TIME * 1.3 + w_pos.x * 1.7 + w_pos.y);
	VERTEX.y += sway * 0.02 * sin(TIME * 1.7 + w_pos.z * 2.1);
}

void fragment() {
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
	if (bump > 0.0) {
		vec3 px = dFdx(w_pos);
		vec3 py = dFdy(w_pos);
		vec3 r1 = cross(py, n);
		vec3 r2 = cross(n, px);
		float det = dot(px, r1);
		float rise_x = (texture(albedo_map, UV + dFdx(UV)).r - tex.r) * bump;
		float rise_y = (texture(albedo_map, UV + dFdy(UV)).r - tex.r) * bump;
		n = normalize(abs(det) * n - sign(det) * (rise_x * r1 + rise_y * r2));
	}
	float dull = rough;
	vec3 c = tex.rgb * tint * COLOR.rgb * COLOR.rgb * mix(vec3(1.0), shade, COLOR.a);
#ifdef BOOK
	c = binding(c);
#endif
	vec4 bk = bake_at(w_pos);
	float under = bk.b * step(w_pos.y, bk.a * 10.0 + 0.1);
	vec3 shine = emissive * texture(emissive_map, UV).rgb;
	vec3 v = normalize(CAMERA_POSITION_WORLD - w_pos);
	float edge = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0);
	if (wet + moss > 0.0) {
		float broad = 0.5 + 0.5 * sin(w_pos.x * 1.7 + sin(w_pos.z * 1.3) * 1.4) * sin(w_pos.z * 2.1 + sin(w_pos.x * 0.9) * 1.7);
		float fine = 0.5 + 0.5 * sin(w_pos.x * 9.0 + sin(w_pos.z * 7.0 + w_pos.y * 5.0) * 2.0) * sin(w_pos.z * 11.0 + w_pos.y * 8.0);
		float w = wet * mix(1.0, smoothstep(0.3, 0.95, bk.r), under) * (0.5 + 0.5 * broad) * max(n.y, 0.25);
		c *= 1.0 - 0.42 * w;
		dull = mix(dull, 0.17, w);
		shine += horizon * w * 0.34 * edge;
		float mo = moss * smoothstep(0.35, 0.85, n.y + 0.55 * (broad * 0.6 + fine * 0.4) - 0.25) * (1.0 - under);
		c = mix(c, vec3(0.085, 0.125, 0.03) * (0.55 + 0.7 * fine), mo * 0.85);
	}
	// rain darkens and glosses whatever stands under open sky
	if (wetness > 0.0 && (w_pos.y > -3.2 || w_pos.z > 8.46)) {
		float o = wetness * (1.0 - under);
		float up = max(n.y, 0.0);
		c *= 1.0 - o * (leaf > 0.5 ? 0.14 : 0.2 + 0.16 * up);
		dull = mix(dull, leaf > 0.5 ? 0.45 : 0.2, o * (0.25 + 0.5 * up));
	}
	vec3 e = light_at(w_pos, n);
	if (gloss > 0.5) {
		vec3 sky = vec3(0.46, 0.51, 0.52) * sky_k * mix(1.0, 0.05 + 0.55 * bk.r, under) * step(-3.2, w_pos.y) + 0.2 * e;
		shine += sky * sky_share(clamp(dot(n, v), 0.0, 1.0), dull);
	}
	ALBEDO = c * (1.0 - 0.5 * metal);
	EMISSION = min(ALBEDO * e * PI_INV + shine, vec3(6.0));
	ROUGHNESS = dull;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

#include "res://house/shaders/lamps.gdshaderinc"
