shader_type spatial;
render_mode unshaded;
uniform sampler2D dimples : hint_normal,filter_linear_mipmap_anisotropic;
void fragment(){
 vec2 h=texture(dimples,UV).rg*2.-1.;
 vec3 n=normalize(NORMAL + 1.34*(h.x*TANGENT+h.y*BINORMAL));
 vec3 nw=normalize(mat3(INV_VIEW_MATRIX)*n);
 vec3 sun=normalize(vec3(-.47,.62,.65));
 float lambert=dot(nw,sun);
 float sky=nw.y*.5+.5;
 float gleam=pow(max(0.,dot(n,normalize(VIEW+mat3(VIEW_MATRIX)*sun))),22.);
 float wrap=smoothstep(-.36,1.,lambert);
 vec3 col=mix(vec3(.51,.56,.47),vec3(.76,.84,.97),sky);
 col=mix(col,vec3(1.,.973,.892),.92*wrap)+.08*gleam;
 col-=.13*dot(h,h);
 col+=.05*pow(1.-max(0.,dot(VIEW,n)),3.);
 ALBEDO=col;
}
