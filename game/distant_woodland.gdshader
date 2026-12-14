shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D elevations : source_color, filter_linear_mipmap, repeat_disable;
varying vec2 tree_uv;
varying vec3 tint;
varying float depth_tone;

void vertex() {
	// Face the horizontal camera bearing while leaving the roots fixed in the ground.
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 up = vec3(0.0, 1.0, 0.0);
	mat4 facing = mat4(vec4(right * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(up * length(MODEL_MATRIX[1].xyz), 0.0), vec4(cross(right, up), 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing;
	float across = INSTANCE_CUSTOM.a < 0.5 ? UV.x : 1.0 - UV.x;
	tree_uv = vec2((floor(INSTANCE_CUSTOM.r * 3.0 + 0.5) + across) * 0.25, UV.y);
	tint = mix(vec3(0.86, 0.94, 0.92), vec3(1.10, 1.04, 0.95), INSTANCE_CUSTOM.g);
	depth_tone = INSTANCE_CUSTOM.b;
}

void fragment() {
	vec4 tree = texture(elevations, tree_uv);
	ALBEDO = mix(tree.rgb * tint, vec3(0.43, 0.52, 0.48), 0.15 + depth_tone * 0.16);
	ALPHA = tree.a;
	ALPHA_SCISSOR_THRESHOLD = 0.40;
}
