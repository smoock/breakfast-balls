// Adjacent land at 2.5 m per texel. White is water. Use RGB for the
// other classes so image import never treats fairways as transparent.
uniform sampler2D context_map : repeat_disable, filter_linear;
uniform vec2 context_origin;
uniform vec2 context_x;
uniform vec2 context_z;

// The dry-land byte is 128. Roads and water extend in opposite directions,
// leaving independent green and sand distances even where their lips meet.
float water_cover(float land) {
	return clamp((land*255.0-128.0)/127.0,0.0,1.0);
}

float road_cover(float land) {
	return clamp(1.0-land*(255.0/128.0),0.0,1.0);
}

vec4 surrounding_plan(vec2 p) {
	vec3 cover = textureLod(context_map,context_origin + p.x*context_x + p.y*context_z,0.0).rgb;
	float water = min(cover.r,min(cover.g,cover.b));
	return vec4(cover-vec3(water),mix(128.0/255.0,1.0,water));
}
