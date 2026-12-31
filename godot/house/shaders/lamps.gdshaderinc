// How Godot's lamps shine on the house: like on any other thing, with a gleam on what is smooth. The sun is part of the light map already.
void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		float nl = max(dot(NORMAL, LIGHT), 0.0);
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * nl / PI;
		if (ROUGHNESS < 0.72) {
			vec3 h = normalize(LIGHT + VIEW);
			float a = ROUGHNESS * ROUGHNESS;
			float nh = max(dot(NORMAL, h), 0.0);
			float k = nh * nh * (a * a - 1.0) + 1.0;
			float f = 0.04 + 0.96 * pow(1.0 - max(dot(VIEW, h), 0.0), 5.0);
			SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * nl * f * a * a / (12.566 * k * k * mix(1.0, max(dot(NORMAL, VIEW), 0.1), 0.5));
		}
	}
}
