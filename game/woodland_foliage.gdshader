shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

uniform sampler2D leaf_spray : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 course_wind = vec2(0.0);
varying vec3 crown_normal;
varying vec3 tree_tint;

void vertex() {
	// Each tree has its own phase. UV.y travels from the tip to the attached stem.
	vec3 foot = MODEL_MATRIX[3].xyz;
	float phase = dot(foot.xz, vec2(0.37, 0.21));
	float gust = sin(TIME * 1.33 + phase) + 0.32 * sin(TIME * 2.41 + phase * 0.61);
	float tip = 1.0 - UV.y;
	vec3 sway = vec3(course_wind.x, 0.0, course_wind.y) * (0.009 * gust);
	// Project the world wind into the rotated, nonuniformly sized tree's local frame.
	mat3 axes = mat3(MODEL_MATRIX);
	vec3 local_sway = (transpose(axes) * sway) /
		vec3(dot(axes[0], axes[0]), dot(axes[1], axes[1]), dot(axes[2], axes[2]));
	VERTEX += local_sway * (0.16 + tip * tip) * smoothstep(4.0, 14.0, VERTEX.y);
	crown_normal = MODELVIEW_NORMAL_MATRIX * NORMAL;
	tree_tint = mix(vec3(0.88, 0.95, 0.98), vec3(1.06, 1.00, 0.88), fract(phase * 1.618));
}

void fragment() {
	vec4 spray = texture(leaf_spray, UV, -0.60);
	ALBEDO = spray.rgb * COLOR.rgb * tree_tint;
	ALPHA = spray.a;
	ALPHA_SCISSOR_THRESHOLD = 0.48;
	// A bifacial spray has a common crown normal on both sides of its folded sheet.
	NORMAL = normalize(crown_normal);
	ROUGHNESS = 0.95;
}
