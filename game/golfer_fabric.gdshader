shader_type spatial;
render_mode cull_back;

uniform sampler2D weave : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec3 dye : source_color = vec3(1.0);
uniform bool strands = false;
uniform bool knit = false;
varying vec3 tint;

void vertex() {
	tint = OUTPUT_IS_SRGB ? pow(COLOR.rgb, vec3(1.0 / 2.2)) : COLOR.rgb;
}

void fragment() {
	vec3 base = tint * dye;
	if (knit) {
		base *= texture(weave, UV).rgb;
	}
	if (strands) {
		// Each ribbon is combed along V. Filter the smaller fibres away on the tee.
		float flow = UV.x + 0.13 * sin(9.0 * UV.y + UV.x);
		float detail = 1.0 - smoothstep(0.018, 0.16, fwidth(flow));
		float streak = 0.10 * sin(11.0 * flow) + 0.12 * sin(23.0 * flow + sin(7.0 * flow));
		base *= 1.0 + detail * streak;
	}
	ALBEDO = base;
	EMISSION = base * (strands ? 0.13 : 0.18);
	ROUGHNESS = strands ? 0.65 : 0.86;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float diffuse = smoothstep(-0.26, 1.24, nl);
	float shade = mix(0.14, 1.0, ATTENUATION);
	DIFFUSE_LIGHT += LIGHT_COLOR * diffuse * shade * (0.51 / PI);
	float grazing = pow(1.0 - max(0.0, dot(NORMAL,VIEW)), 3.0);
	SPECULAR_LIGHT += LIGHT_COLOR * grazing * diffuse * shade * (strands ? 0.037 : 0.018);
}
