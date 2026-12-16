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
	vec4 edge = textureLod(TEXTURE,p,3.2);
	if (any(lessThan(p,vec2(0.0))) || any(greaterThan(p,vec2(1.0)))) {
		plan = surrounding_plan(world);
		edge = plan;
	}
	vec3 field = sandhills ? vec3(0.865,0.815,0.682) : vec3(0.894,0.898,0.808);
	field = mix(field,vec3(0.741,0.804,0.635),smoothstep(0.0,0.4,plan.r));
	float stripe = smoothstep(-0.06,0.06,sin(dot(p/TEXTURE_PIXEL_SIZE,vec2(0.019,0.095))));
	field = mix(field,vec3(0.525,0.667,0.467)+stripe*0.039,smoothstep(0.42,0.98,plan.r));
	field = mix(field,vec3(0.714,0.812,0.545),plan.g);
	field = mix(field,vec3(0.918,0.816,0.596),plan.b);
	field = mix(field,vec3(0.400,0.608,0.643),plan.a);
	field = mix(field,vec3(0.745,0.694,0.62),min(plan.g,plan.b));
	vec3 rim = 4.0*edge.gba*(1.0-edge.gba);
	field *= 1.0-0.25*max(max(rim.x,rim.y),rim.z);
	COLOR = vec4(field,1.0);
}
