shader_type spatial;
render_mode unshaded;
varying vec2 p;
void vertex(){p=VERTEX.xz/.24;}
void fragment(){
 float r=length(p);
 vec3 shade=vec3(.015,.056,.051);
 float inside=length(p-vec2(.11,.42));
 vec3 wall=mix(vec3(.09,.163,.13),vec3(.30,.36,.31),smoothstep(-.85,.28,-p.y));
 wall*=mix(.49,1.,smoothstep(.91,.97,inside));
 vec3 rgb=mix(shade,wall,smoothstep(.87,.89,inside));
 rgb=mix(rgb,vec3(.085,.121,.041),smoothstep(.94,.96,r));
 ALBEDO=rgb;
}
