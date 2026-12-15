shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;

// One opaque pass for the leaves, shoots and five-lobed flowers. Use the
// relative warmth of the vertex paint to distinguish petal tissue from leaves.
uniform sampler2D leaf_detail : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 local;
varying vec3 axis_weight;
varying float petal;
varying float lightness;

void vertex() {
	local = VERTEX;
	vec3 n = NORMAL*NORMAL;
	axis_weight = n / max(0.001,n.x+n.y+n.z);
	petal = smoothstep(-0.005,0.04,COLOR.r-COLOR.g*0.67);
	lightness = 0.93 + 0.12*fract(dot(MODEL_MATRIX[3].xz,vec2(0.21,0.57)));
}

void fragment() {
	// Project the existing foliage atlas on all sides of the shrub. No extra
	// meshes or transparent layers are needed along the far bank.
	vec3 p = local*1.78;
	vec4 leaf = texture(leaf_detail,p.zy)*axis_weight.x
		+ texture(leaf_detail,p.xz)*axis_weight.y
		+ texture(leaf_detail,p.xy)*axis_weight.z;
	float top = smoothstep(-0.1,1.52,local.y);
	vec3 shoot = mix(vec3(0.041,0.104,0.046),leaf.rgb,leaf.a*0.90);
	vec3 green = (COLOR.rgb*0.54 + shoot*0.76)*(0.73+0.36*top);
	vec3 bloom = COLOR.rgb*vec3(0.86,0.87,0.87)+vec3(0.036,0.026,0.022);
	ALBEDO = mix(green,bloom,petal)*lightness;
	ROUGHNESS = mix(0.72,0.91,petal);
	SPECULAR = mix(0.25,0.12,petal);
	// Soft transmission through the petal rims keeps the backlit side pink.
	EMISSION = bloom*(0.045*petal*top);
}
