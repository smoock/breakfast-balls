shader_type spatial;
render_mode diffuse_lambert_wrap;

// The Blender sculpts store skin pigment in RGB and portrait coverage in A.
// This remains an opaque surface. Hairline, ears and neck need no cutout pass.
uniform sampler2D roster_art : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grain : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 complexion : source_color = vec3(1.0);
uniform bool portrait = false;

varying vec3 pigment;

void vertex() {
	// glTF sends linear vertex colours, Compatibility shades in display space.
	pigment = OUTPUT_IS_SRGB ? pow(COLOR.rgb, vec3(1.0 / 2.2)) : COLOR.rgb;
}

void fragment() {
	vec3 skin = pigment * complexion;
	if (portrait) {
		skin = mix(skin, texture(roster_art, UV).rgb, COLOR.a);
	} else {
		skin *= texture(grain, UV).rgb;
	}
	ALBEDO = skin;
	SPECULAR = 0.22;
	ROUGHNESS = 0.68;
	// Warm bounce from the ground keeps the eyes readable underneath the peak.
	EMISSION = skin * vec3(0.27, 0.23, 0.21);
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = smoothstep(-0.58, 1.18, nl);
	float shade = mix(0.20, 1.0, ATTENUATION);
	DIFFUSE_LIGHT += LIGHT_COLOR * wrap * shade * (0.55 / PI);
	vec3 h = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += LIGHT_COLOR * pow(max(dot(NORMAL,h), 0.0), 22.0) * 0.015 * ATTENUATION;
}
