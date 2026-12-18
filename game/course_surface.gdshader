shader_type spatial;
#include "res://game/course_context.gdshaderinc"

uniform vec4 tee_area = vec4(0,0,8,5);
uniform sampler2D turf_grain : repeat_enable, filter_linear_mipmap_anisotropic;
// The alpha channel stores the relative height of the overlapping needles.
uniform sampler2D pine_straw : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D canopy_map : repeat_disable, filter_linear, hint_default_black;
uniform vec2 canopy_extent = vec2(350.0, 550.0);

// The portable survey mask is shared with CourseMap.lie_at and the book.
uniform sampler2D course_mask : repeat_disable, filter_linear_mipmap_anisotropic;
uniform vec2 map_extent = vec2(0.0);
uniform vec3 edge_radius;
uniform bool links = false;
uniform bool sandhills = false;
uniform bool pacific = false;
uniform bool bluffs = false;
uniform bool open_ocean = false;
uniform bool surroundings = false;
uniform float altitude = 0.0;
uniform float hole_length = 400.0;
uniform float route_x[9];
uniform float route_width[9];
varying vec3 world_pos;

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}

float ellipse_distance(vec2 p, vec4 e) {
	return (length((p-e.xy)/e.zw)-1.0)*min(e.z,e.w);
}

vec2 section(int i) { return vec2(route_x[i],route_width[i]); }

// Catmull-Rom interpolation matches Layouts.profile along the playing corridor.
vec2 fairway(float z) {
	float at = clamp(-z/hole_length,0.0,1.0)*8.0;
	int i = min(7,int(at));
	float t = at-float(i);
	vec2 a = section(max(0,i-1)), b = section(i), c = section(i+1), d = section(min(8,i+2));
	return b+0.5*t*((c-a)+t*((2.0*a-5.0*b+4.0*c-d)+t*(3.0*(b-c)+d-a)));
}

float inside_edge(float edge, float softness) {
	float aa = max(softness, fwidth(edge)*0.58);
	return 1.0-smoothstep(-aa,aa,edge);
}

void vertex() { world_pos = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }

void fragment() {
	vec2 p = world_pos.xz;
	vec2 dpdx = dFdx(p), dpdy = dFdy(p);
	float footprint = max(length(dpdx),length(dpdy));
	vec2 route = fairway(p.y);
	float tee = inside_edge(ellipse_distance(p,tee_area),0.08);
	vec2 map_uv = vec2(p.x+175.0,65.0-p.y)/map_extent;
	vec4 plan = open_ocean ? vec4(0.0,0.0,0.0,1.0) : texture(course_mask,map_uv);
	vec4 border = open_ocean ? plan : textureLod(course_mask,map_uv,3.0);
	if (surroundings) {
		plan = surrounding_plan(p);
		border = plan;
	}
	// Recover distances in metres. At address a mowing line has a physical
	// width. From the air let the prefiltered map take over as it gets smaller
	// than a pixel, so the lines stay steady during camera movement.
	float far_view = surroundings ? 1.0 : smoothstep(0.18,0.75,footprint);
	float road_edge = (4.0*plan.a-1.0)*edge_radius.x;
	float water_edge = (3.0-4.0*plan.a)*edge_radius.x;
	float road = mix(inside_edge(road_edge,0.04),road_cover(plan.a),far_view);
	float water = mix(inside_edge(water_edge,0.05),water_cover(plan.a),far_view);
	float first_edge = (1.0-4.0*plan.r)*edge_radius.r;
	float fair_edge = (sandhills ? 1.0-2.0*plan.r : 3.0-4.0*plan.r)*edge_radius.r;
	float green_edge = (1.0-2.0*plan.g)*edge_radius.g;
	float sand_edge = (1.0-2.0*plan.b)*edge_radius.b;
	float fair = mix(inside_edge(fair_edge,0.040),sandhills ? plan.r : smoothstep(0.5,1.0,plan.r),far_view);
	float first = sandhills ? fair : mix(inside_edge(first_edge,0.055),smoothstep(0.0,0.5,plan.r),far_view);
	float putting = mix(inside_edge(green_edge,0.032),plan.g,far_view);
	float collar = mix(inside_edge(green_edge-0.90,0.045),max(putting,smoothstep(0.0,0.5,border.g)),far_view);
	float sand = mix(inside_edge(sand_edge,0.028),plan.b,far_view);
	float short_cut = max(max(fair,tee),collar);

	// Broad changes of grass colour follow the ground. Two independent scales of
	// filtered blade detail keep the short nap on a green distinct from the rough.
	float growth = noise(p*0.082)-0.5;
	float tufts = noise(p*1.43)-0.5;
	float blades = texture(turf_grain, p/2.95).r - 0.5;
	float nap = texture(turf_grain, vec2(p.y,-p.x)/1.08).r - 0.5;
	float stripes = tanh(3.6*sin((p.y+p.x*0.19-route.x*0.22)*0.375));
	float sheen = 0.80 + 0.20*dot(VIEW,NORMAL);
	vec3 rough = vec3(0.170,0.301,0.142) + growth*vec3(0.060,0.054,0.026);
	vec3 fair_color = vec3(0.287,0.434,0.206)*(1.0+0.034*stripes*sheen);
	if (links) {
		rough = vec3(0.423,0.400,0.188) + growth*vec3(0.21,0.17,0.08);
		fair_color = vec3(0.365,0.449,0.221)*(1.0+0.018*stripes);
	} else if (sandhills) {
		rough = mix(vec3(0.349,0.328,0.153),vec3(0.697,0.566,0.388),
			smoothstep(-0.38,0.05,growth+tufts*0.49+blades*0.76));
	} else if (pacific) {
		rough *= vec3(1.12,1.05,1.06);
		fair_color *= vec3(1.01,1.03,1.12);
	}
	vec3 grass = mix(rough,vec3(0.232,0.363,0.177),first);
	grass = mix(grass,fair_color,fair);
	// The perimeter pass follows the green, independent of the broad stripes.
	// Let the nap turn along the collar and just inside the putting surface.
	float perimeter = (1.0-smoothstep(0.40,0.47,-green_edge))*(1.0-far_view);
	grass = mix(grass,vec3(0.266,0.411,0.193)*(1.0+0.024*tufts),collar);
	float roll = tanh(2.8*sin((p.x-p.y*0.38)*1.41));
	grass = mix(grass,vec3(0.389,0.515,0.270)*mix(1.0+0.014*roll,0.970,perimeter),putting);
	grass = mix(grass,vec3(0.307,0.446,0.216)*(1.0+0.028*roll),tee);
	grass *= 1.0 + mix(0.66*blades+0.073*tufts, (0.52-0.22*putting)*nap+0.037*tufts,short_cut);
	grass *= 1.0 + growth*mix(0.13,0.04,putting);

	// Pine beds follow actual groves. Broken edges extend into the second cut.
	float canopy = texture(canopy_map,vec2(p.x+175.0,65.0-p.y)/canopy_extent).r;
	float needle_edge = canopy + 0.25*growth + 0.18*tufts + 0.26*blades;
	float litter = smoothstep(0.16,0.42,needle_edge)*(1.0-max(first,short_cut));
	vec4 straw = texture(pine_straw,p/1.32);
	vec3 needles = straw.rgb*(1.02+0.29*growth-0.16*canopy);
	needles *= 1.0-0.32*smoothstep(0.85,1.0,canopy);
	grass = mix(grass,needles,litter);
	if (pacific) {
		float slope_edge = 1.0-abs((mat3(INV_VIEW_MATRIX) * NORMAL).y);
		float stone = smoothstep(0.065,0.38,slope_edge+growth*0.083);
		stone = max(stone,1.0-smoothstep(1.4,4.0,world_pos.y+altitude+tufts));
		vec3 cliff = vec3(0.432,0.375,0.302)*(1.0+growth*0.29+tufts*0.23+blades*0.35);
		if (bluffs) {
			// Coastal scrub breaks up the pale sandstone faces at Torrey.
			float brush = smoothstep(-0.21,0.15,growth+0.38*tufts+blades*0.6-slope_edge);
			cliff = mix(vec3(0.595,0.429,0.272),vec3(0.205,0.230,0.124),brush);
			cliff *= 0.97+tufts*0.34+blades*0.53;
			stone = max(stone,smoothstep(0.021,0.12,slope_edge+growth*0.035));
		}
		grass = mix(grass,cliff,stone*(1.0-short_cut));
	}
	float relief = mix(blades*0.006,nap*mix(0.0024,0.00085,putting),short_cut);
	relief = mix(relief,(straw.a-0.5)*0.008,litter);

	// Bright quartz sand, soft occlusion at the lip and fine parallel rake lines.
	float lip_shade = 1.0-smoothstep(0.0,0.50,-sand_edge);
	grass *= 1.0-0.10*(1.0-smoothstep(0.0,0.12,sand_edge))*(1.0-far_view);
	float rake = sin(p.x*49.0+sin(p.y*0.38)*3.0)*(1.0-smoothstep(0.025,0.092,footprint));
	vec3 quartz = vec3(0.651,0.626,0.571)*(1.0+tufts*0.05+nap*0.16+rake*0.017);
	quartz *= 1.0-mix(0.21*lip_shade+0.15*(1.0-smoothstep(0.0,0.085,-sand_edge)),0.025,far_view);
	float slope = 1.0-abs((mat3(INV_VIEW_MATRIX)*NORMAL).y);
	quartz *= 1.0-0.29*smoothstep(0.01,0.15,slope);
	if (links) {
		// Layers of cut turf show at the steep lips of the pot bunkers.
		float lip = mix(1.0-smoothstep(0.18,0.56,-sand_edge),1.0-smoothstep(0.41,0.75,border.b),far_view);
		float layers = sin(world_pos.y*64.0+tufts*0.6)*(1.0-smoothstep(0.03,0.18,footprint));
		vec3 sod = vec3(0.194,0.147,0.079)*(0.93+layers*0.22+blades*0.43);
		quartz = mix(quartz,sod,lip*smoothstep(0.003,0.044,slope));
	}
	vec3 surface = mix(grass,quartz,sand);
	surface = mix(surface,vec3(0.505,0.482,0.435)*(1.0+tufts*0.12+blades*0.22),road);
	relief = mix(relief,nap*0.0015+rake*0.0011,sand);
	// Catch sunlight on the cut turf above the sand without a second mesh.
	relief -= 0.016*smoothstep(0.0,0.16,-sand_edge);

	// Reconstruct a shallow bump from the actual screen footprint of each cut.
	// Limit the gradient close up and fade before distant surfaces can shimmer.
	vec3 u = dFdx(VERTEX), v = dFdy(VERTEX);
	vec3 tx = cross(v,NORMAL), ty = cross(NORMAL,u);
	float det = dot(u,tx);
	vec3 relief_slope = sign(det)*(dFdx(relief)*tx + dFdy(relief)*ty)/max(abs(det),0.0000001);
	NORMAL = normalize(NORMAL-clamp(relief_slope,vec3(-0.21),vec3(0.21))*(1.0-smoothstep(0.018,0.115,footprint)));

	float wet_edge = 2.5 - 5.0*water_cover(border.a);
	float damp = 1.0-smoothstep(0.0,0.65,wet_edge);
	// The damp fringe catches a narrow broken line of exposed soil.
	float rim = 1.0-smoothstep(0.015,0.20,wet_edge-0.14*tufts-0.12*blades);
	surface = mix(surface,vec3(0.202,0.196,0.112)*(1.0+0.48*blades),0.74*rim);
	surface *= 1.0-0.23*damp;
	ALBEDO = surface;
	ROUGHNESS = mix(0.95,0.80,putting);
	SPECULAR = mix(0.16,0.26,short_cut);
	if (water>0.001) {
		// A rippled normal reflects the WorldEnvironment panorama. Shift from
		// green shallows to blue sky at grazing angles without a second camera.
		vec2 wind = vec2(TIME*0.21,TIME*0.47);
		vec2 swell = vec2(noise(p*vec2(0.90,2.24)-wind),noise(p.yx*vec2(1.84,1.15)+wind.yx))-0.5;
		float ripple = sin(p.y*12.2+p.x*2.0+TIME+4.1*tufts+6.1*swell.x);
		ripple *= 1.0-smoothstep(0.08,0.26,footprint);
		vec3 wave = vec3(swell.x*0.081+ripple*0.008,1.0,swell.y*0.086+ripple*0.013);
		NORMAL = normalize(mix(NORMAL,mat3(VIEW_MATRIX)*wave,water));
		float shallow = 1.0-smoothstep(0.0,2.3,-wet_edge);
		float horizon = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),3.0);
		// Trace a low-cost reflection against the tree cover texture. A closer
		// tree occludes more sky than the same crown on the far bank.
		vec3 ray = mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
		float shade = 0.0;
		for (int k=0; k<8; k++) {
			float reach = max(0.0,-wet_edge)+6.0+float(k)*11.0;
			vec2 xz = p+ray.xz*reach;
			float cover = textureLod(canopy_map,vec2(xz.x+175.0,65.0-xz.y)/canopy_extent,0.0).r;
			float crown = smoothstep(0.09,0.87,cover)*(1.0-smoothstep(12.0,24.0,ray.y*reach));
			shade = max(shade,crown);
		}
		float reflected = shade*(0.70+0.25*growth+0.32*tufts);
		vec3 bed = mix(vec3(0.048,0.149,0.143),vec3(0.197,0.240,0.150),shallow*(0.78+blades*0.30));
		vec3 reflected_sky = mix(vec3(0.197,0.310,0.364),vec3(0.061,0.137,0.103),reflected);
		if (pacific && world_pos.y+altitude < 3.0) {
			bed = mix(vec3(0.044,0.223,0.275), vec3(0.101,0.374,0.363),shallow);
			// Foam follows the mapped shoreline, including rocks that stand
			// several metres offshore. Keep inland ponds and deep water calm.
			if (!open_ocean && !surroundings) {
				float coast = 1.0-water_cover(textureLod(course_mask,map_uv,5.7).a);
				float crest = sin(coast*28.0+TIME*1.6+0.83*growth+0.24*swell.x);
				float froth = smoothstep(-0.17,0.56,swell.x+tufts+0.41*crest+coast);
				float surf = smoothstep(0.035,0.35,coast);
				bed = mix(bed,vec3(0.68,0.78,0.76),surf*froth*0.86);
				horizon *= 1.0-0.65*surf;
			}
		}
		ALBEDO = mix(surface,mix(bed,reflected_sky,horizon),water);
		ROUGHNESS = mix(ROUGHNESS,0.17+0.17*shallow+0.31*reflected,water);
		SPECULAR = mix(SPECULAR,0.42-0.34*reflected,water);
	}
}
