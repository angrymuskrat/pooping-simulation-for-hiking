shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform int kind = 0; // 0 soil, 1 stone, 2 bark, 3 blades, 4 pine, 5 support
uniform bool forest = false;
uniform vec2 rise;

uniform vec2 heel;
uniform vec2 support;
uniform float support_size;
uniform float hook;
varying vec3 site;
varying vec3 face;

void vertex(){
	site=VERTEX;
	face=NORMAL;
	float r=length(VERTEX.xz);
	if(kind<=3 && kind!=2){
		float factor=1.0-smoothstep(1.13,3.8,r);
		VERTEX.y+=dot(VERTEX.xz,rise)*factor;


		NORMAL=normalize(NORMAL-vec3(rise.x,0.0,rise.y)*factor*NORMAL.y);
	}
}
vec3 tile(vec2 q,vec2 offset){
	vec2 st=abs(fract(q*0.5)*2.0-1.0);
	return textureGrad(atlas,offset+vec2(0.006)+st*0.488,dFdx(q)*0.49,dFdy(q)*0.49).rgb;
}
void fragment(){

	vec3 c=COLOR.rgb;
	if(kind==3){c*=vec3(0.42,0.49,0.29);}
	float r=length(site.xz);
	if(kind==0){
		vec2 q=site.xz;
		vec2 t=forest?vec2(0.,0.5):vec2(0.5,0.5);
		c=tile(q*1.12,t)*0.64+tile(vec2(q.x-q.y,q.y+q.x)*0.44+0.17,t)*0.36;
		vec3 rock=tile(q*0.76,vec2(0.0));
		float path=1.0-smoothstep(0.40,1.08,r+0.2*sin(7.*q.x)*cos(8.*q.y));
		c=mix(c,rock*(forest?vec3(0.55,0.43,0.28):vec3(1.0)),path*(forest?0.46:0.94));
		float dist=min(length(q-heel),length(q+heel));
		c*=mix(0.37,1.0,smoothstep(0.02,0.27,dist));
		c*=mix(0.42,1.0,smoothstep(support_size*0.8,support_size*1.6,length(q-support)));
		c*=forest?vec3(0.82,1.,0.79):vec3(0.86,0.92,1.0);
	} else if(kind==1 || kind==5){
		vec3 weights=pow(abs(face),vec3(5.0));
		weights/=max(dot(weights,vec3(1.)),0.001);
		vec3 q=site*0.98+vec3(0.52,0.12,0.50);
		c*=tile(q.zy,vec2(0.0))*weights.x+tile(q.xz,vec2(0.0))*weights.y+tile(q.xy,vec2(0.0))*weights.z;
		c*=mix(0.63,1.12,smoothstep(-0.08,0.28,site.y));
		if(kind==5){
			vec2 uv=vec2(site.x+site.z,site.y+site.z*0.52);
			float grain=tile(uv*5.,vec2(0.)).r;
			float grooves=sin(uv.y*76.+sin(uv.x*21.)+grain*3.);
			float pits=smoothstep(0.42,0.95,grooves)*smoothstep(0.5,1.,hook);
			c=mix(vec3(0.49,0.47,0.45),c,0.45+hook*0.55);
			c*=1.+hook*(grain-0.5)-pits*0.65;
		}
	} else if(kind==2){
		c=tile(UV*vec2(1.,12.5),vec2(0.5,0.0))*mix(0.45,0.99,smoothstep(0.,0.8,site.y));
	}
	if(!FRONT_FACING){ NORMAL=-NORMAL; }
	if(kind<=1 || kind==5 || kind==2){
		float bump=dot(c,vec3(0.3,0.55,0.15));
		NORMAL=normalize(NORMAL-0.65*(dFdx(bump)*normalize(dFdx(VERTEX))+dFdy(bump)*normalize(dFdy(VERTEX))));
	}
	ALBEDO=mix(c,vec3(0.29,0.42,0.54),smoothstep(4.,23.,r)*0.57);
	ROUGHNESS=kind==5 ? mix(0.32,0.98,hook) : 0.93;
	SPECULAR=0.17;
}
