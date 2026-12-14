shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float distance_layer = 0.0;
uniform sampler2D canopy_grain : repeat_enable, filter_linear_mipmap;
varying vec3 world_pos;
varying vec3 slope_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	slope_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 normal = normalize(slope_normal);
	// Raking light reveals folds and wooded gullies through the haze of successive ridges.
	float light = dot(normal, normalize(vec3(-0.43, 0.19, 0.83)));
	float crowns = texture(canopy_grain, world_pos.xz / 160.0).r;
	float stands = texture(canopy_grain, world_pos.xz / 3200.0 + vec2(0.17, 0.39)).r;
	float ridges = smoothstep(-0.32, 0.74, light + 0.38 * (stands - 0.5));
	vec3 forest = mix(vec3(0.151,0.252,0.243), vec3(0.376,0.448,0.316), ridges);
	forest *= 0.73 + 0.42 * crowns + 0.12 * stands;
	ALBEDO = mix(forest, vec3(0.507,0.607,0.65), distance_layer * 0.26);
}
