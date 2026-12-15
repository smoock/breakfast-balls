shader_type spatial;

// Match the Blender metal and enamel with a soft horizon reflection where
// the course sky's panorama ends. Keep the engine's sky and sun highlights.
uniform float polish = 0.28;
uniform float metal = 0.58;
uniform sampler2D marks : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform bool left_handed = false;
varying vec3 tint;

void vertex() {
	tint = OUTPUT_IS_SRGB ? pow(COLOR.rgb, vec3(1.0 / 2.2)) : COLOR.rgb;
}

void fragment() {
	vec3 reflected = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
	float ground = smoothstep(-0.3, 0.07, reflected.y);
	vec3 bounce = mix(vec3(0.09, 0.12, 0.085), vec3(0.23, 0.26, 0.27), ground);
	vec2 badge = vec2(left_handed ? 1.0 - UV.x : UV.x, UV.y);
	vec3 finish = tint * texture(marks, badge).rgb;
	ALBEDO = finish;
	METALLIC = metal;
	ROUGHNESS = polish;
	EMISSION = finish * bounce * metal;
}
