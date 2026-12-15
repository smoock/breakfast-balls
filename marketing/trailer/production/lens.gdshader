shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;
uniform sampler2D plate : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float focal;
uniform float blur_strength;
uniform float glow;
void vertex(){ POSITION=vec4(VERTEX.xy,1.,1.); }
void fragment(){
 vec2 uv=SCREEN_UV;
 vec3 ndc=vec3(uv,textureLod(depth,uv,0.).x)*2.-1.;
 vec4 pos=INV_PROJECTION_MATRIX*vec4(ndc,1.);
 float d=-pos.z/pos.w;
 float defocus=clamp(abs((d-focal)/max(d,.01))-.12,0.,1.0);
 float lod=smoothstep(0.,1.,defocus)*blur_strength;
 vec3 col=textureLod(plate,uv,0.).rgb;
 if(lod>.1){
    vec2 stepv=vec2(.00074,0.) * lod*lod;
    mat2 rot=mat2(vec2(-.73737,.67549),vec2(-.67549,-.73737));
    for(int i=1;i<=32;i++){
        stepv=rot*stepv;
        vec2 du=stepv * vec2(.5625,1.)*sqrt(float(i)/32.);
        col+=textureLod(plate, uv+du, 0.).rgb;
    }
    col/=33.;
 }
 vec3 soft=textureLod(plate,uv,4.2).rgb;
 col+=glow*pow(soft,vec3(3.0))*vec3(.11,.10,.06);
 // Morning light, cool shadows and a little film contrast.
 float y=dot(col,vec3(.2126,.7152,.0722));
 col=mix(vec3(y),col,1.15);
 col=(col-.38)*1.085+.39;
 col+=vec3(-.015,.019,.028)*(1.-y)+vec3(.024,.006,-.025)*y;
 vec2 edge=(uv-vec2(0.5))*vec2(1.22,1.0);
 col*=1.-.23*dot(edge,edge);
 ALBEDO=col;
}
