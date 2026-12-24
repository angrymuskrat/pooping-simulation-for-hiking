shader_type spatial;
render_mode cull_disabled;
uniform float water;
uniform float displacement;
uniform float torn;
uniform float layers;
uniform bool section=true;
varying vec2 sheet;
varying float layer;

void vertex(){
	sheet=VERTEX.xz;
	layer=UV2.x;
	float r=length(sheet);
	float a=atan(sheet.y,sheet.x+0.000001);
	// Eight independently curling sectors with ragged inner tips.
	float split=smoothstep(0.0,0.78,torn);
	float flap=1.0-smoothstep(0.0,0.63,r);
	float edge=0.5+0.5*cos(8.*a);
	float rr=r+split*flap*(0.236+0.125*edge+0.018*sin(53.*a));
	float angle=a-(UV.x-0.5)*split*flap*0.59;
	VERTEX.xz=vec2(cos(angle),sin(angle))*rr;
	float sag=1.0-smoothstep(0.0,1.0,r);
	VERTEX.y=-layer*0.026-displacement*sag*(1.0-split*0.69);
	VERTEX.y-=flap*split*(0.52-0.21*edge+0.025*sin(5.*a));
	VERTEX.y-=pow(max(0.,r-1.21),1.25)*0.43;
}
float grain(vec2 q){
	return fract(sin(dot(floor(q),vec2(12.9898,78.233)))*43758.5453);
}
void fragment(){
	float cut_edge=max(0.23,abs(sheet.x)*0.992);
	if(layer>=layers || (section && sheet.y>cut_edge)) discard;
	float r=length(sheet);
	float speck=grain(sheet*340.);
	float spread=r+0.022*sin(sheet.x*40.)+0.011*cos(sheet.y*57.)+0.016*speck;
	float wet=(1.-smoothstep(0.08+water*0.68,0.22+water*0.81,spread))*smoothstep(0.,0.17,water);
	vec3 paper=mix(vec3(0.69,0.68,0.63),vec3(0.06,0.44,0.66),wet*(0.54+water*0.42));
	paper*=0.91+0.13*speck+0.025*cos(sheet.x*182.)*sin(sheet.y*182.);
	paper*=1.0-0.34*smoothstep(0.90,1.04,r)*(1.-smoothstep(1.20,1.29,r));
	paper*=0.72+0.28*smoothstep(0.06,0.27,r);
	paper*=1.-0.21*smoothstep(cut_edge-0.017,cut_edge,sheet.y)*float(section);
	ALBEDO=paper*(1.0-0.067*layer);
	vec3 n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	NORMAL=dot(n,VIEW)>0.?n:-n;
	ROUGHNESS=mix(0.88,0.37,wet);
}
