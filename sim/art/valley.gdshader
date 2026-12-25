shader_type sky;
uniform sampler2D landscape : source_color, filter_linear_mipmap;
uniform float angle = 0.0;
void sky() {
	vec3 d = normalize(EYEDIR);
	float azimuth = atan(d.x,-d.z) + 0.32;
	float u = abs(fract(azimuth / 3.141593 + angle)*2.0-1.0);
	float v = 0.35 - asin(clamp(d.y,-1.0,1.0))*1.04;
	vec3 plate = textureLod(landscape,vec2(0.11+0.78*u,clamp(v,0.005,0.995)),0.0).rgb;
	vec3 high = mix(vec3(0.13,0.34,0.64),vec3(0.026,0.11,0.26),smoothstep(0.55,1.0,d.y));
	plate = mix(plate,high,1.0-smoothstep(-0.06,0.09,v));
	plate = mix(plate,vec3(0.14,0.19,0.23),smoothstep(0.85,1.25,v));
	COLOR = plate*0.80+vec3(0.105,0.135,0.16);
}
