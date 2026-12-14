shader_type spatial;
uniform vec4 tee_area = vec4(0,0,8,5);
uniform sampler2D turf_grain : repeat_enable, filter_linear_mipmap_anisotropic;
// The alpha channel stores the relative height of the overlapping needles.
uniform sampler2D pine_straw : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D canopy_map : repeat_disable, filter_linear, hint_default_black;
uniform vec2 canopy_extent = vec2(350.0, 550.0);

uniform float hole_length = 400.0;
uniform float route_x[9];
uniform float route_width[9];
uniform vec4 green;
uniform vec4 green_shape;
uniform int bunker_count = 0;
uniform vec4 bunker_ellipses[8];
uniform int pond_count = 0;
uniform vec4 pond_ellipses[24];
uniform int creek_count = 0;
uniform vec2 creek_path[24];
uniform float creek_radius = 4.5;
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

// Inverse of Course.bunker_point, including the curved face and waist.
float sand_distance(vec2 p, vec4 e) {
	vec2 local = (p-e.xy)/e.zw;
	vec2 n = normalize(green.xy-e.xy);
	float q = dot(local,vec2(n.y,-n.x));
	float v = (dot(local,n)-q*(0.54*q+0.16)+0.09)/(0.77+0.42*q*q);
	return (length(vec2(q,v))-1.0)*min(e.z,e.w);
}

// Invert the same rotated and curved green as Course.green_uv and the yardage book.
float green_distance(vec2 p) {
	vec2 v = p - green.xy;
	vec2 local = vec2(dot(v,green_shape.xy), dot(v,vec2(-green_shape.y,green_shape.x))) / green.zw;
	float x = local.x;
	for (int step_i=0; step_i<3; step_i++) {
		float y = local.y - green_shape.z*x*x;
		x = local.x / (1.0 + green_shape.w * clamp(y,-1.2,1.2));
	}
	return (length(vec2(x,local.y-green_shape.z*x*x))-1.0)*min(green.z,green.w);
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
	float fair_edge = abs(p.x-route.x)-route.y;
	float route_end = inside_edge(max(p.y+15.0,-hole_length-p.y),1.6);
	float fair = inside_edge(fair_edge,0.18)*route_end;
	float first = inside_edge(fair_edge-7.0,0.35)*route_end;
	float gd = green_distance(p);
	float collar = inside_edge(gd-1.72,0.18);
	float putting = inside_edge(gd,0.065);
	float tee = inside_edge(ellipse_distance(p,tee_area),0.08);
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
	vec3 grass = mix(rough,vec3(0.232,0.363,0.177),first);
	grass = mix(grass,fair_color,fair);
	grass = mix(grass,vec3(0.256,0.408,0.185),collar);
	float roll = tanh(2.8*sin((p.x-p.y*0.38)*1.41));
	grass = mix(grass,vec3(0.389,0.515,0.270)*(1.0+0.014*roll),putting);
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
	float relief = mix(blades*0.006,nap*mix(0.0024,0.00085,putting),short_cut);
	relief = mix(relief,(straw.a-0.5)*0.008,litter);

	float sand_edge = 10000.0;
	for (int h=0; h<8; h++) {
		if (h>=bunker_count) break;
		sand_edge = min(sand_edge,sand_distance(p,bunker_ellipses[h]));
	}
	float sand = inside_edge(sand_edge,0.022);
	grass *= 1.0-0.16*(1.0-smoothstep(0.0,0.28,sand_edge));
	// Bright quartz sand, soft occlusion at the lip and fine parallel rake lines.
	float rake = sin(p.x*49.0+sin(p.y*0.38)*3.0)*(1.0-smoothstep(0.025,0.092,footprint));
	vec3 quartz = vec3(0.706,0.681,0.626)*(1.0+tufts*0.05+nap*0.16+rake*0.017);
	quartz *= mix(1.0,0.68,smoothstep(-1.55,0.0,sand_edge));
	vec3 surface = mix(grass,quartz,sand);
	relief = mix(relief,nap*0.0015+rake*0.0011,sand);

	// Reconstruct a shallow bump from the actual screen footprint of each cut.
	// Limit the gradient close up and fade before distant surfaces can shimmer.
	vec3 u = dFdx(VERTEX), v = dFdy(VERTEX);
	vec3 tx = cross(v,NORMAL), ty = cross(NORMAL,u);
	float det = dot(u,tx);
	vec3 slope = sign(det)*(dFdx(relief)*tx + dFdy(relief)*ty)/max(abs(det),0.0000001);
	NORMAL = normalize(NORMAL-clamp(slope,vec3(-0.21),vec3(0.21))*(1.0-smoothstep(0.018,0.115,footprint)));

	float wet_edge = 10000.0;
	for (int h=0; h<24; h++) {
		if (h>=pond_count) break;
		wet_edge = min(wet_edge,ellipse_distance(p,pond_ellipses[h]));
	}
	for (int h=1; h<24; h++) {
		if (h>=creek_count) break;
		vec2 a=creek_path[h-1], ab=creek_path[h]-a;
		float along=clamp(dot(p-a,ab)/dot(ab,ab),0.0,1.0);
		wet_edge=min(wet_edge,length(p-a-ab*along)-creek_radius);
	}
	float water = inside_edge(wet_edge,0.02);
	float damp = 1.0-smoothstep(0.0,0.65,wet_edge);
	// The damp fringe catches a narrow broken line of exposed soil.
	float rim = 1.0-smoothstep(0.015,0.20,wet_edge-0.14*tufts-0.12*blades);
	surface = mix(surface,vec3(0.202,0.196,0.112)*(1.0+0.48*blades),0.74*rim);
	surface *= 1.0-0.23*damp;
	ALBEDO = surface;
	ROUGHNESS = mix(0.95,0.80,putting);
	SPECULAR = mix(0.16,0.26,short_cut);
	if (water>0.0) {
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
		ALBEDO = mix(surface,mix(bed,reflected_sky,horizon),water);
		ROUGHNESS = mix(ROUGHNESS,0.17+0.17*shallow+0.31*reflected,water);
		SPECULAR = mix(SPECULAR,0.42-0.34*reflected,water);
	}
}
