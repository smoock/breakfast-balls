shader_type canvas_item;
render_mode unshaded;

#include "res://game/course_context.gdshaderinc"

uniform bool sandhills = false;
uniform vec4 page;
uniform vec2 map_extent;

// Same linear classification channels as course_surface, printed at book scale.
void fragment() {
	vec2 world = page.xy + UV*page.zw;
	vec2 p = vec2(world.x+175.0,65.0-world.y)/map_extent;
	vec4 plan = texture(TEXTURE,p);
	if (any(lessThan(p,vec2(0.0))) || any(greaterThan(p,vec2(1.0)))) {
		plan = surrounding_plan(world);
	}
	vec3 field = sandhills ? vec3(0.865,0.815,0.682) : vec3(0.894,0.898,0.808);
	if (!sandhills) field = mix(field,vec3(0.741,0.804,0.635),smoothstep(0.0,0.5,plan.r));
	float stripe = smoothstep(-0.06,0.06,sin(dot(p/TEXTURE_PIXEL_SIZE,vec2(0.019,0.095))));
	field = mix(field,vec3(0.525,0.667,0.467)+stripe*0.039,smoothstep(sandhills ? 0.0 : 0.5,1.0,plan.r));
	// Scale the ink to the printed page. A fixed mip would shade a metre-wide
	// band around the green when the player opens the putting inset.
	vec3 detail = vec3(plan.gb,water_cover(plan.a));
	vec3 aa = clamp(fwidth(detail)*0.75,vec3(0.016),vec3(0.5));
	vec3 cover = smoothstep(vec3(0.5)-aa,vec3(0.5)+aa,detail);
	field = mix(field,vec3(0.714,0.812,0.545),cover.x);
	field = mix(field,vec3(0.918,0.816,0.596),cover.y);
	field = mix(field,vec3(0.745,0.694,0.62),road_cover(plan.a));
	field = mix(field,vec3(0.400,0.608,0.643),cover.z);
	vec3 rim = 1.0-smoothstep(vec3(0.0),min(aa*1.85,vec3(0.5)),abs(detail-0.5));
	field *= 1.0-0.20*max(max(rim.x,rim.y),rim.z);
	COLOR = vec4(field,1.0);
}
