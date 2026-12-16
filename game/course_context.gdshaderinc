// Adjacent land at 2.5 m per texel. White is water. Use RGB for the
// other classes so image import never treats fairways as transparent.
uniform sampler2D context_map : repeat_disable, filter_linear;
uniform vec2 context_origin;
uniform vec2 context_x;
uniform vec2 context_z;

vec4 surrounding_plan(vec2 p) {
	vec3 cover = textureLod(context_map,context_origin + p.x*context_x + p.y*context_z,0.0).rgb;
	float water = min(cover.r,min(cover.g,cover.b));
	return vec4(cover-vec3(water),water);
}
