shader_type spatial;
uniform vec4 tee_area = vec4(0,0,8,5);
uniform sampler2D turf_grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D canopy_map : repeat_disable, filter_linear, hint_default_black;
uniform vec2 canopy_extent = vec2(350.0, 550.0);

uniform float hole_length=400.0;
uniform float route_x[5];
uniform float route_width[5];
uniform vec4 green;
uniform int bunker_count=0;
uniform vec4 bunker_ellipses[8];
uniform int pond_count=0;
uniform vec4 pond_ellipses[24];
uniform int creek_count=0;
uniform vec2 creek_path[24];
varying vec3 world_pos;

float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
 vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
float ellipse_distance(vec2 p,vec4 e) { return (length((p-e.xy)/e.zw)-1.0)*min(e.z,e.w); }
void vertex() { world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment() {
 vec2 p=world_pos.xz;
 float at=clamp(-p.y/hole_length,0.0,1.0)*4.0;
 int i=min(3,int(at)); float t=smoothstep(0.0,1.0,at-float(i));
 float route=mix(route_x[i],route_x[i+1],t);
 float width=mix(route_width[i],route_width[i+1],t);
 float fair_edge=abs(p.x-route)-width;
 float route_end=(1.0-smoothstep(-20.0,-15.0,p.y))*smoothstep(-hole_length-2.0,-hole_length+2.0,p.y);
 float fair=(1.0-smoothstep(-0.22,0.22,fair_edge))*route_end;
 float first=(1.0-smoothstep(6.5,7.5,fair_edge))*route_end;
 float mowing = tanh(3.0 * sin((p.y + p.x * 0.31 - route * 0.16) * 0.35));
 float patch = noise(p * 0.11);
 vec3 rough = mix(vec3(0.172, 0.273, 0.137), vec3(0.222, 0.321, 0.150), patch);
 vec3 fair_color = vec3(0.299, 0.433, 0.225) * (1.0 + 0.064 * mowing);
 vec3 grass = mix(rough, vec3(0.245, 0.36, 0.179), first);
 grass=mix(grass,fair_color,fair);
 float gd=ellipse_distance(p,green);
 grass=mix(grass,vec3(0.287,0.389,0.201),1.0-smoothstep(1.3,2.2,gd));
 float putting=1.0-smoothstep(-0.10,0.10,gd);
 vec3 green_color=vec3(0.385,0.50,0.284)*(1.0+0.022*sin((p.x+p.y*0.27)*1.05));
 grass=mix(grass,green_color,putting);
 float tee=1.0-smoothstep(-0.1,0.1,ellipse_distance(p,tee_area));
 grass=mix(grass,vec3(0.337,0.449,0.233)*(1.0+0.036*tanh(sin(p.x*0.9+p.y*0.22)*3.0)),tee);
 // Shorter cuts have a finer and more even grain. Mips filter the blades at a grazing angle.
 float longer_blades = texture(turf_grain, p / 3.1).r - 0.5;
 float short_blades = texture(turf_grain, vec2(p.y, -p.x) / 1.35).r - 0.5;
 float short_cut = max(max(fair, tee), putting);
 grass *= 1.0 + mix(0.70 * longer_blades, (0.47 - 0.19 * putting) * short_blades, short_cut);
 grass *= 1.0 + (patch - 0.5) * mix(0.072,0.023,putting);
 float canopy = texture(canopy_map, vec2(p.x + 175.0, 65.0 - p.y) / canopy_extent).r;
 float litter = smoothstep(0.06, 0.95, canopy + (patch - 0.5) * 0.31);
 vec3 forest_floor = mix(vec3(0.20, 0.225, 0.134), vec3(0.283, 0.239, 0.155), patch);
 grass = mix(grass, forest_floor * (1.0 + 0.72 * longer_blades), litter * (1.0 - max(first, max(tee, putting))));
 float footprint=max(length(dFdx(p)),length(dFdy(p)));
 float sand_edge=10000.0;
 for(int h=0;h<8;h++) {
  if(h>=bunker_count) break;
  sand_edge=min(sand_edge,ellipse_distance(p,bunker_ellipses[h]));
 }
 float aa=max(0.025,fwidth(sand_edge)*0.65);
 float sand=1.0-smoothstep(-aa,aa,sand_edge);
 // A narrow cut turf lip and warm, gently shaded bowl; no surrounding beige disc.
 grass*=1.0-0.14*(1.0-smoothstep(0.0,0.26,sand_edge));
 float rake=sin(p.x*21.0+sin(p.y*0.38)*2.0)*(1.0-smoothstep(0.06,0.25,footprint));
 vec3 sand_color=vec3(0.73,0.669,0.548)*(1.0+(noise(p*1.7)-0.5)*0.045+short_blades*0.12+rake*0.016);
 sand_color*=mix(1.0,0.84,smoothstep(-0.8,0.0,sand_edge));
 vec3 surface=mix(grass,sand_color,sand);
 float wet_edge=10000.0;
 for(int h=0;h<24;h++) {
  if(h>=pond_count) break;
  wet_edge=min(wet_edge,ellipse_distance(p,pond_ellipses[h]));
 }
 for(int h=1;h<24;h++) {
  if(h>=creek_count) break;
  vec2 a=creek_path[h-1], ab=creek_path[h]-a;
  float along=clamp(dot(p-a,ab)/dot(ab,ab),0.0,1.0);
  wet_edge=min(wet_edge,length(p-a-ab*along)-4.5);
 }
 float wet_aa=max(0.025,fwidth(wet_edge)*0.65);
 float water=1.0-smoothstep(-wet_aa,wet_aa,wet_edge);
 float damp=1.0-smoothstep(0.0,0.7,wet_edge);
 surface=mix(surface,surface*vec3(0.70,0.77,0.72),damp*0.52);
 ALBEDO = surface;
 ROUGHNESS = 0.94;
 SPECULAR = 0.18;
 if (water > 0.0) {
  vec2 swell = vec2(sin(dot(p, vec2(2.4, 0.9)) + TIME * 0.72 + patch * 3.0),
                    sin(dot(p, vec2(-1.1, 3.7)) - TIME * 0.58));
  float ripple = sin(p.y * 15.2 + p.x * 4.0 + TIME + 2.1*swell.x);
  ripple *= 1.0 - smoothstep(0.08,0.26,footprint);
  vec3 wave_normal = vec3(swell.x*0.053 + ripple*0.025, 0.0, swell.y*0.038 + ripple*0.022);
  NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * wave_normal * water);
  float shallow = 1.0 - smoothstep(0.0, 2.6, -wet_edge);
  vec3 bed = mix(vec3(0.057,0.166,0.169),vec3(0.225,0.292,0.193),shallow*(0.78 + longer_blades*0.3));
  ALBEDO = mix(surface, bed, water);
  ROUGHNESS = mix(0.94, 0.14 + 0.16*shallow, water);
  SPECULAR = mix(0.18, 0.76, water);
 }
}
