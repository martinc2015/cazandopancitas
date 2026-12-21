shader_type spatial;
render_mode cull_disabled;
uniform float mip_bias = 0.0;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform highp sampler2D walk : filter_nearest, repeat_disable;
varying vec3 surface_pos;
varying float style;
varying float fabric;
varying float adornment;
mat4 pose(int bone,int frame){
	int x=bone*3;
	return transpose(mat4(texelFetch(walk,ivec2(x,frame),0),texelFetch(walk,ivec2(x+1,frame),0),texelFetch(walk,ivec2(x+2,frame),0),vec4(0,0,0,1)));
}
void vertex(){
	surface_pos=VERTEX;
	style=floor(UV2.x/256.0);
	fabric=floor(UV2.y/256.0);
	adornment=round(INSTANCE_CUSTOM.a*32.0);
	float phase=fract(TIME*(.58+INSTANCE_CUSTOM.g*.53)+INSTANCE_CUSTOM.r)*32.0;
	float blend=mod(UV2.y,256.0)/255.0;
	int row=int(UV2.x/256.0)*32;
	int f=row+int(phase);
	int g=row+(int(phase)+1)%32;
	ivec2 bones=ivec2(int(UV2.x)/16%16,int(UV2.x)%16);
	mat4 m=pose(bones.x,f)*blend+pose(bones.y,f)*(1.0-blend);
	mat4 n=pose(bones.x,g)*blend+pose(bones.y,g)*(1.0-blend);
	m=m*(1.0-fract(phase))+n*fract(phase);
	VERTEX=(m*vec4(VERTEX,1)).xyz*vec3(-1,1,-1);
	NORMAL=normalize(mat3(m)*NORMAL)*vec3(-1,1,-1);
}
void fragment(){
	vec4 tex=texture(atlas,UV,mip_bias);
	if(tex.a < (fabric>4.5?.29:.43)) discard;

	vec3 p=surface_pos;
	float detail=1.0-smoothstep(5.0,13.0,length(VERTEX));
	vec3 tint=tex.rgb;
	if(fabric>4.5) tint=mix(vec3(.30,.19,.135),tint,tex.a*.87);
	if(fabric>3.5 && fabric<4.5) tint=mix(tint,vec3(dot(tint,vec3(.22,.67,.11))),.46);
	float rough=.78;
	float spec=.29;
	if(fabric<.5){
		rough=.6;
		tint*=vec3(.93,.85,.81);
	} else if(fabric<1.5){
		if(p.y>.82 && style!=0.0){
			float luma=dot(tint,vec3(.3,.55,.15));
			vec3 dye=vec3(.7)+.48*cos(vec3(.1,2.2,4.3)+style*2.3);
			tint=mix(tint,luma*dye,smoothstep(.82,1.03,p.y)*(style==1.0?.25:.84));
		}
		float weave=sin(p.y*1800.0)*cos(p.x*1700.0);
		tint*=1.0+.035*weave*(1.0-smoothstep(.0006,.003,fwidth(p.y)));
	} else if(fabric>2.5 && fabric<3.5){
		rough=.49;
		tint*=.78;
		spec=.16;
		if(style==2.0 || style==12.0 || style==18.0) tint*=vec3(1.85,1.24,.95);
	}
	if(fabric<.5 && p.z>.06 && p.y>.93 && p.y<1.21 && abs(p.x)<.14){
		p.y+=style==4.0?.046:.056;
		float tattoo=mod(adornment,4.0);
		float pierce=mod(floor(adornment/4.0),4.0);
		if(adornment>=16.0){
			float lobe=exp(-pow((abs(p.x)-0.038)*29.0,2.0));
			float row=cos((p.y-1.148+abs(p.x)*.14)*97.0);
			float falloff=smoothstep(1.068,1.146,p.y)*(1.0-smoothstep(1.22,1.27,p.y));
			tint*=1.0+(0.14*row*lobe-0.13*exp(-pow(p.x*70.0,2.0)))*detail*falloff;
		}
		float ink=0.0;
		if(tattoo>0.5 && tattoo<1.5){
			vec2 q=vec2(p.x+0.052,p.y-1.154);
			ink=(1.0-smoothstep(.011,.014,length(q)))*smoothstep(.009,.013,length(q-vec2(.004,.003)));
		} else if(tattoo>1.5 && tattoo<2.5){
			vec2 q=vec2(p.x-0.047,p.y-1.117);
			float stem=abs(q.x-q.y*.54);
			ink=(1.0-smoothstep(.001,.003,stem))*(1.0-smoothstep(.021,.027,abs(q.y)));
			for(int k=0;k<3;k++){
				vec2 leaf=q-vec2((float(k)-1.0)*.013,(float(k)-1.0)*.013);
				ink=max(ink,(1.0-smoothstep(.008,.012,length(leaf*vec2(.85,1.72))))*.85);
			}
		} else if(tattoo>2.5){
			vec2 q=vec2(p.x-0.074,p.y-1.115);
			float a=atan(q.y,q.x);
			float petal=abs(length(q)-(.021+.006*cos(a*5.0)));
			ink=(1.0-smoothstep(.0018,.0036,petal))*(1.0-smoothstep(.045,.056,length(q)));
			ink=max(ink,(1.0-smoothstep(.002,.004,abs(q.y+q.x*.44)))*(1.0-smoothstep(.034,.046,abs(q.x))));
		}
		tint=mix(tint,vec3(.107,.126,.145),ink*detail*.95);
		float jewel=0.0;
		vec3 metal=vec3(.73,.83,.87);
		vec2 navel=vec2(p.x,p.y-1.128);
		if(pierce>0.5 && pierce<1.5){
			jewel=(1.0-smoothstep(.0011,.0024,abs(length(navel-vec2(0,-.006))-.0065)))*step(-.012,navel.y);
		} else if(pierce>1.5 && pierce<2.5){
			metal=vec3(.86,.66,.27);
			jewel=max(1.0-smoothstep(.003,.005,length(navel-vec2(0,.007))),1.0-smoothstep(.0035,.0054,length(navel+vec2(0,.006))));
		} else if(pierce>2.5){
			metal=vec3(.26,.69,.82);
			jewel=1.0-smoothstep(.005,.0075,abs(navel.x)+abs(navel.y+.004));
		}
		tint=mix(tint,metal*1.1,jewel*max(detail*.88,0.13));
		float glint=smoothstep(.001,.004,navel.x+navel.y*.24);
		tint*=1.0+jewel*(glint-.5)*.68;
		rough=mix(rough,.19,jewel);
		spec=mix(spec,.65,jewel);
	}

	ALBEDO=tint;
	ROUGHNESS=rough;
	SPECULAR=spec;
}
