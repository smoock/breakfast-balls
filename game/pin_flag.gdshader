shader_type spatial;
render_mode cull_disabled;

uniform vec3 flag_color = vec3(0.95, 0.71, 0.30);
uniform float wind_speed = 3.0;

void vertex() {
	float fly = clamp(VERTEX.x / 1.55, 0.0, 1.0);
	float breeze = smoothstep(0.0, 8.0, wind_speed);
	float phase = fly * 7.2 - TIME * (1.5 + breeze * 2.4) + UV.y * 0.55;
	float amplitude = 0.07 + breeze * 0.14;
	VERTEX.z += fly * amplitude * sin(phase);
	VERTEX.y -= fly * fly * (0.32 - breeze * 0.23);
	VERTEX.x -= fly * (1.0 - breeze) * 0.13;
	NORMAL = normalize(vec3(-amplitude * (sin(phase) + fly * 7.2 * cos(phase)) / 1.55, 0.0, 1.0));
}

void fragment() {
	// A dark sunrise mark and a stitched heading are readable against grass or sky.
	vec2 mark = vec2((UV.x - 0.35) * 1.55, (UV.y - 0.51) * 0.91);
	float edge = max(fwidth(mark.x), fwidth(mark.y));
	float sun = (1.0 - smoothstep(0.15-edge, 0.15+edge, length(mark))) * (1.0 - smoothstep(0.0, edge, mark.y));
	float bar = (1.0 - smoothstep(0.177-edge, 0.177+edge, abs(mark.x))) * (1.0 - smoothstep(0.015-edge, 0.015+edge, abs(mark.y - 0.044)));
	vec3 cloth = mix(flag_color, vec3(0.98, 0.84, 0.51), 1.0 - smoothstep(0.027, 0.035, UV.x));
	ALBEDO = mix(cloth, vec3(0.10, 0.245, 0.19), max(sun, bar));
	ROUGHNESS = 0.91;
	SPECULAR = 0.22;
}
