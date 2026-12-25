shader_type spatial;
render_mode cull_disabled;
uniform bool fine_detail = false;
uniform float walk_time = -1.;
uniform vec2 fade_range;
varying flat float coverage;
uniform sampler2D relief : filter_linear_mipmap, repeat_disable;
uniform float mip_bias = 0.0;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform highp sampler2D walk : filter_nearest, repeat_disable;
varying vec3 surface_pos;
varying float style;
varying float fabric;
uniform sampler2D abdomen_map : filter_linear_mipmap, repeat_disable;
varying flat float adornment;
varying flat float variation;
varying flat float wardrobe;
mat4 pose(int bone,int frame){
	int x=bone*3;
	return transpose(mat4(texelFetch(walk,ivec2(x,frame),0),texelFetch(walk,ivec2(x+1,frame),0),texelFetch(walk,ivec2(x+2,frame),0),vec4(0,0,0,1)));
}
void vertex(){
	// One coverage value for the whole walker, including eyes, hair and clothing.
	float proximity=distance(CAMERA_POSITION_WORLD.xz,MODEL_MATRIX[3].xz)/length(MODEL_MATRIX[0].xyz);
	coverage=walk_time<0.?1.:smoothstep(fade_range.x,fade_range.y,proximity);
	surface_pos=VERTEX;
	style=floor(UV2.x/256.0);
	fabric=floor(UV2.y/256.0);
	adornment=round(INSTANCE_CUSTOM.a*128.0);
	float palette_seed=fract(INSTANCE_CUSTOM.b*4.);
	wardrobe=floor(min(INSTANCE_CUSTOM.b,.999)*4.);
	variation=fract(INSTANCE_CUSTOM.r*5.7+palette_seed*.71+style*.37);
	float personality=variation*2.-1.;
	// Shape the trunk in bind pose. Keep the tracked navel and both hems fixed.
	if(adornment>=64. && fabric==0. && VERTEX.y>.91 && VERTEX.y<1.24 && abs(VERTEX.x)<.22){
		float y=VERTEX.y;
		float flat_belly=step(32.,mod(adornment,64.));
		float trained=step(16.,mod(adornment,32.));
		float shape=max(flat_belly,trained);
		float torso=1.-smoothstep(.17,.22,abs(VERTEX.x));
		float waist=smoothstep(.985,1.116,y)*(1.-smoothstep(1.116,1.217,y));
		float taper=(.012+shape*(.022+.039*variation))*torso;
		VERTEX.x*=1.-waist*taper;
		float lower=smoothstep(.974,1.025,y)*(1.-smoothstep(1.025,1.073,y));
		VERTEX.z+=lower*(.004-shape*(.010+.003*variation))*smoothstep(.08,.146,VERTEX.z)*torso;
		// Keep the hip inside the waistband as the pelvis turns.
		VERTEX.x*=1.-.024*smoothstep(.91,.946,y)*(1.-smoothstep(.964,1.015,y))*torso;
	}
	bool down=INSTANCE_CUSTOM.g<0.;
	float animation_time=walk_time<0.?TIME:walk_time;
	float gait_freq=down?0.:max(abs(INSTANCE_CUSTOM.g),.01);
	float speed_visual=clamp((gait_freq-.72)/.72,0.,1.);
	float move_amount=down?0.:smoothstep(.05,.35,gait_freq);
	if(!down && VERTEX.y>1.5 && (fabric<.5 || fabric>5.5)){
		float period=3.1+2.2*variation;
		float elapsed=mod(animation_time+INSTANCE_CUSTOM.r*period+style*.47,period);
		float close=smoothstep(.0,.065,elapsed)*(1.-smoothstep(.083,.207,elapsed));
		VERTEX+=CUSTOM0.xyz*close;
	}
	// Distance travelled per stride already includes the instance scale.
	float phase=fract(down ? -1.-INSTANCE_CUSTOM.g : animation_time*INSTANCE_CUSTOM.g+INSTANCE_CUSTOM.r)*32.;
	float gait_phase=phase*0.19634954085;
	float posture=variation-.5;
	if(!down && VERTEX.y>1.52){
		float glance=(.06+.06*variation)*sin(animation_time*(.62+.18*variation)+INSTANCE_CUSTOM.r*29.)*smoothstep(1.52,1.60,VERTEX.y);
		float nod=.006*sin(animation_time*(.92+.16*personality)+INSTANCE_CUSTOM.r*13.)*smoothstep(1.56,1.72,VERTEX.y);
		mat2 yaw=mat2(vec2(cos(glance),sin(glance)),vec2(-sin(glance),cos(glance)));
		VERTEX.xz=yaw*(VERTEX.xz-vec2(0,.04))+vec2(0,.04);
		NORMAL.xz=yaw*NORMAL.xz;
		VERTEX.y+=nod;
	}
	// Subtle breathing keeps idle/walking bodies from looking frozen.
	if(!down && fabric!=3.0){
		float breath=.0016*sin(animation_time*(1.35+.22*variation)+INSTANCE_CUSTOM.r*11.)*smoothstep(1.0,1.35,VERTEX.y)*(1.-smoothstep(1.55,1.72,VERTEX.y));
		VERTEX.z+=breath*step(.04,abs(VERTEX.z));
	}
	float blend=mod(UV2.y,256.0)/255.0;
	int row=int(UV2.x/256.0)*32;
	int f=row+int(phase);
	int g=row+(int(phase)+1)%32;
	ivec2 bones=ivec2(int(UV2.x)/16%16,int(UV2.x)%16);
	if(fabric==3.0){
		// Punk crops have a swept raised crest; bohemian hair has longer loose ends.
		if(wardrobe==1.){
			float crest=smoothstep(1.62,1.76,VERTEX.y)*(1.-smoothstep(.029,.091,abs(VERTEX.x)));
			VERTEX.y+=.075*crest;
			VERTEX.x+=.022*crest*personality;
		} else if(wardrobe==2.){
			VERTEX.y-=.032*(1.-smoothstep(1.36,1.61,VERTEX.y));
		}
		// Only the hanging ends lag behind the head.
		float ends=1.-smoothstep(1.29,1.59,VERTEX.y);
		float sway=sin(gait_phase-.8)*(.012+.006*speed_visual);
		VERTEX.x+=ends*(.010+sway);
		VERTEX.z-=ends*(.008+.006*abs(sin(gait_phase*2.))*move_amount);
	}
	mat4 m=pose(bones.x,f)*blend+pose(bones.y,f)*(1.0-blend);
	mat4 n=pose(bones.x,g)*blend+pose(bones.y,g)*(1.0-blend);
	m=m*(1.0-fract(phase))+n*fract(phase);
	VERTEX=(m*vec4(VERTEX,1)).xyz*vec3(-1,1,-1);
	VERTEX.z+=posture*.062*max(0.,VERTEX.y-.92);
	VERTEX.x+=posture*.018*sin(gait_phase)*smoothstep(.15,1.3,VERTEX.y);
	NORMAL=normalize(mat3(m)*NORMAL)*vec3(-1,1,-1);
	// Procedural secondary motion: deterministic per NPC, visual-only.
	if(!down){
		float upper=smoothstep(.72,1.52,VERTEX.y);
		float lower=smoothstep(.10,.95,VERTEX.y)*(1.-smoothstep(1.05,1.45,VERTEX.y));
		float head=smoothstep(1.52,1.72,VERTEX.y);
		float torso_band=smoothstep(.92,1.28,VERTEX.y)*(1.-smoothstep(1.32,1.58,VERTEX.y));
		float step_bob=(.0035+.0025*speed_visual)*sin(gait_phase*2.+.25)*move_amount;
		float hip_sway=(.004+.003*variation)*sin(gait_phase)*move_amount;
		float shoulder_twist=(.006+.004*speed_visual)*sin(gait_phase+1.5707963+personality*.35)*upper*move_amount;
		float torso_counter=(.003+.002*speed_visual)*sin(gait_phase+3.14159)*torso_band*move_amount;
		float head_counter=(.0025+.0015*speed_visual)*sin(gait_phase+2.4)*head*move_amount;
		VERTEX.y+=step_bob*upper;
		VERTEX.x+=hip_sway*lower+shoulder_twist+torso_counter-head_counter*.6;
		VERTEX.z+=(.002+.0015*speed_visual)*sin(gait_phase*2.+.8)*torso_band*move_amount;
		// Small speed-responsive arm energy (visual only; bones already carry the swing).
		float limb=smoothstep(.72,.92,VERTEX.y)*(1.-smoothstep(1.42,1.60,VERTEX.y))*step(.14,abs(VERTEX.x));
		VERTEX.x+=sign(VERTEX.x)*(.0015+.0025*speed_visual)*sin(gait_phase*2.+.4)*limb*move_amount;
	}
	if(down){
		// Packed hit code: whole 2.0 steps above the frozen phase (crowd.gd).
		float hit_code=floor((-1.-INSTANCE_CUSTOM.g)*.5);
		float hit_zone=floor(hit_code/10.);
		float hit_rem=hit_code-hit_zone*10.;
		float hit_variant=floor(hit_rem/2.);
		float hit_side=mod(hit_rem,2.)>.5?1.:-1.;
		// Fold at the knees and hips as the MultiMesh tilts. The feet and
		// shoulder line settle separately, without another animation texture.
		float up=clamp(normalize(MODEL_MATRIX[1].xyz).y,0.,1.);
		float bend=4.*up*(1.-up);
		float knee=1.-smoothstep(.46,.98,VERTEX.y);
		float shin=smoothstep(.03,.48,VERTEX.y);
		VERTEX.z-=.30*bend*knee*shin;
		VERTEX.y-=.13*bend*shin;
		VERTEX.z-=.16*bend*smoothstep(.99,1.68,VERTEX.y);
		// Ease the trailing foot down to the street instead of clipping through it.
		VERTEX.z=mix(VERTEX.z,min(VERTEX.z,.165),1.-smoothstep(0.,.25,up));
		if(hit_code>.5){
			// Per-zone folds: head snap, torso curl, wounded-leg fold harder
			// than the healthy one, and the hit arm clutching to the torso.
			float zone_head=1.-smoothstep(0.,.1,abs(hit_zone));
			float zone_torso=1.-smoothstep(0.,.1,abs(hit_zone-1.));
			float zone_legs=1.-smoothstep(0.,.1,abs(hit_zone-2.));
			float zone_arms=1.-smoothstep(0.,.1,abs(hit_zone-3.));
			float zone_feet=1.-smoothstep(0.,.1,abs(hit_zone-4.));
			float settle_f=1.-up;
			float transient=bend*1.6+settle_f;
			float snap_head=zone_head*(.09+.02*hit_variant)*transient;
			float headw=smoothstep(1.40,1.58,VERTEX.y);
			float snap_dir=mod(hit_variant,2.)<.5?-1.:1.;
			VERTEX.z+=snap_dir*snap_head*headw;
			VERTEX.x+=hit_side*snap_head*.5*headw;
			VERTEX.y-=snap_head*.4*headw;
			float curl_t=zone_torso*(.05+.02*hit_variant)*transient;
			float spinew=smoothstep(.95,1.45,VERTEX.y);
			float curl_dir=mod(hit_variant,3.)<1.5?1.:-1.;
			VERTEX.z+=curl_dir*curl_t*spinew;
			VERTEX.x+=hit_side*curl_t*.4*spinew;
			VERTEX.y-=curl_t*.6*spinew;
			float side_match=.35+.65*step(0.,VERTEX.x*hit_side);
			float knee_w=(1.-smoothstep(.40,.95,VERTEX.y))*smoothstep(.05,.40,VERTEX.y);
			float zone_legall=max(zone_legs,zone_feet);
			float leg_fold=zone_legall*side_match*(.08+.025*hit_variant)*transient;
			VERTEX.z-=leg_fold*knee_w*1.6;
			VERTEX.y-=leg_fold*knee_w*.7;
			float hip_w=smoothstep(.55,.95,VERTEX.y)*(1.-smoothstep(.95,1.05,VERTEX.y));
			VERTEX.z-=leg_fold*hip_w*.8;
			// A ruined foot folds the whole shin back and buckles both knees.
			float foot_w=(1.-smoothstep(.06,.26,VERTEX.y))*side_match;
			float foot_fold=zone_feet*(.10+.03*hit_variant)*transient;
			VERTEX.z-=foot_fold*foot_w*1.8;
			VERTEX.y-=foot_fold*foot_w*.5;
			VERTEX.z-=foot_fold*knee_w*.9;
			float arm_w=step(.14,abs(VERTEX.x))*(.35+.65*step(0.,VERTEX.x*hit_side))*smoothstep(.85,1.05,VERTEX.y)*(1.-smoothstep(1.45,1.58,VERTEX.y));
			float clutch=zone_arms*(.07+.02*hit_variant)*transient;
			VERTEX.x-=sign(VERTEX.x)*clutch*arm_w*1.4;
			VERTEX.y+=clutch*arm_w*.9;
			VERTEX.z-=clutch*arm_w*.7;
			float shoulder_w=step(1.25,VERTEX.y)*step(.10,abs(VERTEX.x))*step(0.,VERTEX.x*hit_side);
			VERTEX.y-=zone_arms*.05*settle_f*shoulder_w;
		}
	}
}
void fragment(){
	// Stable screen-door fade keeps depth writes and the opaque MultiMesh batches.
	if(coverage<1.){
		float threshold=fract(52.982*fract(dot(floor(FRAGCOORD.xy),vec2(.06711,.00584))));
		if(coverage<=threshold) discard;
	}
	vec4 tex=texture(atlas,UV,mip_bias);
	if(tex.a < (fabric>4.5?.24:(fabric==3.0?.32:.43))) discard;

	vec3 p=surface_pos;
	float detail=1.0-smoothstep(5.0,13.0,length(VERTEX));
	vec3 tint=tex.rgb;
	vec3 micro=vec3(0.);
	if(fine_detail){
		// Cotangent frame from the animated surface; no extra tangent stream on Web.
		vec3 dx=dFdx(VERTEX), dy=dFdy(VERTEX);
		vec2 du=dFdx(UV), dv=dFdy(UV);
		vec3 u=cross(dy,NORMAL), v=cross(NORMAL,dx);
		vec3 tangent=u*du.x+v*dv.x;
		vec3 bitangent=u*du.y+v*dv.y;
		float scale=inversesqrt(max(max(dot(tangent,tangent),dot(bitangent,bitangent)),1e-16));
		micro=(texture(relief,UV,mip_bias).rgb-vec3(.502))*2.*detail;
		if(fabric<=2.){
			float gain=fabric==0.?.27:(fabric==1.?.86:.72);
			NORMAL=normalize(NORMAL+(tangent*micro.r-bitangent*micro.g)*scale*gain);
			tint*=1.+(fabric==0.?.36:.67)*micro.b;
		}
	}
	if(fabric>4.5){
		vec3 base=mod(style,3.)==0.?vec3(.185,.101,.067):vec3(.225,.142,.092);
		tint=mix(base,tint*.6,tex.a*.8);
	}
	// The eye tile has a separate iris for each side.
	if(fabric>3.5 && fabric<4.5){
		vec2 tile=fract(UV*16.0);
		vec2 eye=tile-(tile.x>.5?vec2(.706,.297):vec2(.291,.706));
		float radius=length(eye);
		float iris=1.0-smoothstep(.103,.119,radius);
		float pupil=smoothstep(.031,.045,radius);
		vec3 hue=mod(style,5.)<.5?vec3(.10,.215,.19):vec3(.29,.15,.065);
		float fibers=dot(tint,vec3(.48,.4,.12));
		vec3 color=hue*(.25+fibers*4.)*pupil*(1.-smoothstep(.085,.116,radius));
		tint=mix(tint*vec3(1.16,1.21,1.25),color+vec3(.013,.009,.008),iris);
		float glint=1.-smoothstep(.009,.022,length(eye-vec2(-.032,-.04)));
		tint+=vec3(.62,.71,.79)*glint;
	}
	EMISSION=vec3(0.);
	float rough=.78;
	float spec=.29;
	if(fabric>3.5 && fabric<4.5){rough=.22;spec=.56;}
	if(fabric<.5){
		float edge=1.-max(0.,dot(NORMAL,VIEW));
		float soft=edge*edge*detail;
		float shadow_wrap=clamp(.5+.35*dot(NORMAL,vec3(.12,.9,.28)),0.,1.);
		rough=clamp(.58-.13*micro.b-.04*soft,.40,.72);
		spec=mix(.18,.30,soft);
		tint*=mix(vec3(.90,.78,.72),vec3(.96,.86,.82),shadow_wrap);
		if(adornment>=64.) tint*=mix(vec3(.90,.83,.79),vec3(1.04,1.03,1.01),variation);
		// Subtle warm bounce to avoid plastic skin.
		tint+=tint*vec3(.14,.06,.04)*soft;
		tint+=vec3(.015,.006,.004)*shadow_wrap*detail;
		if(fine_detail){
			// Attenuate pore detail once the pixel footprint exceeds a millimetre.
			float pore=fract(52.982*fract(dot(floor(UV*19500.),vec2(.06711,.00584))));
			tint*=1.+(pore-.5)*.052*(1.-smoothstep(.00045,.0016,length(fwidth(p))));
		}
	} else if(fabric<1.5){
		if(p.y>.82 && style!=0.0){
			float luma=dot(tint,vec3(.3,.55,.15));
			vec3 dye=vec3(.7)+.48*cos(vec3(.1,2.2,4.3)+style*2.3);
			tint=mix(tint,luma*dye,smoothstep(.82,1.03,p.y)*(style==1.0?.25:.84));
		}
		float weave=sin((p.y+p.x*.3)*2400.0)*cos((p.x+p.z)*1850.0);
		float fold=sin((p.x*14.+p.y*21.)+style)*.5+.5;
		tint*=1.0+(.075+.03*fold)*weave*(1.0-smoothstep(.0006,.003,fwidth(p.y)));
		rough=clamp(.86-.08*fold,.72,.92);
		spec=.18;
	} else if(fabric==2.){
		float upper=smoothstep(.018,.042,p.y);
		float leather=step(2.,mod(style,4.));
		rough=mix(.93,mix(.64,.41,leather),upper);
		spec=mix(.14,.42,upper);
		tint*=mix(.64,1.05,upper);
		tint*=1.-.13*smoothstep(.099,.15,p.y);
		tint*=1.-smoothstep(.087,.123,p.y)*leather*.55;
		if(leather>.5 && tex.r>.6 && tex.b>.52) tint*=vec3(.21,.15,.11);
	} else if(fabric>2.5 && fabric<3.5){
		// Break up the uniform gloss along the direction of the locks.
		float strand=sin((UV.x*1.7+UV.y*.31)*17820.)*sin(UV.y*1640.);
		float sheen=pow(max(0.,1.-abs(dot(NORMAL,VIEW))),2.2);
		float roots=smoothstep(1.52,1.73,p.y);
		tint*=mix(1.14,.70,roots)*(1.+.14*strand*detail);
		tint+=vec3(.06,.045,.034)*sheen*detail;
		rough=.54+.10*strand;
		spec=.24;
		if(style==2.0 || style==12.0 || style==18.0) tint*=vec3(1.85,1.24,.95);
	}
	if(wardrobe>0.5 && fabric==1.){
		float luma=dot(tint,vec3(.28,.58,.14));
		float torso=smoothstep(.79,1.05,p.y)*(1.-smoothstep(1.45,1.59,p.y));
		if(wardrobe==1.){
			vec3 charcoal=mix(vec3(.040,.043,.062),vec3(.082,.041,.068),variation);
			tint=mix(tint*.63,charcoal*(.76+luma*.73),torso);
			float patch=1.-smoothstep(.033,.039,length(vec2((abs(p.x)-.079)*1.06,p.y-1.32)));
			float rivet=1.-smoothstep(.004,.008,abs(fract((p.y+.011)*34.)-.5)*.029);
			float seam=1.-smoothstep(.005,.012,abs(p.x));
			tint+=torso*smoothstep(.06,.115,p.z)*(vec3(.57,.12,.28)*patch*.65+vec3(.35)*seam*rivet*.5);
			rough=mix(rough,.54,torso);
		} else if(wardrobe==2.){
			vec2 coord=vec2(p.x*1.13,p.y-1.29);
			float swirl=fract(length(coord)*9.0+atan(coord.y,coord.x)*.33+.16*sin(coord.x*29.));
			vec3 ochre=mix(vec3(.62,.30,.09),vec3(.11,.48,.40),variation);
			vec3 woven=mix(ochre,mix(vec3(.73,.53,.28),vec3(.54,.26,.49),variation),smoothstep(.22,.7,swirl));
			tint=mix(tint,woven*(.64+luma*.79),torso*.88);
		} else {
			vec3 jersey=mix(vec3(.08,.30,.69),vec3(.55,.10,.12),variation);
			float side=abs(p.x);
			float stripe=1.-smoothstep(.010,.018,abs(side-.16));
			float chest=smoothstep(1.22,1.245,p.y)*(1.-smoothstep(1.28,1.295,p.y));
			vec3 panel=mix(jersey,vec3(.73,.78,.80),max(stripe,chest*.38)*.91);
			tint=mix(tint,panel*(.74+luma*.72),torso*.89);
		}
	} else if(wardrobe==1. && fabric==3.){
		vec3 dye=mix(vec3(.77,.08,.31),vec3(.13,.62,.62),step(.49,variation));
		float crest=smoothstep(1.63,1.75,p.y)*(1.-smoothstep(.034,.084,abs(p.x)));
		tint=mix(tint,dye*(.55+dot(tint,vec3(.24,.56,.20))*.69),crest*.94);
	} else if(wardrobe==2. && (fabric==3. || (fabric==0. && p.z>.08))){
		float band=smoothstep(1.621,1.636,p.y)*(1.-smoothstep(1.665,1.681,p.y));
		vec3 textile=mix(vec3(.22,.53,.34),vec3(.79,.29,.12),variation);
		tint=mix(tint,textile*(.76+.24*sin(p.x*77.+p.z*62.)),band*.91);
	}
	if(adornment>=64. && fabric<.5 && detail>.01 && p.z>.055 && p.y>.94 && p.y<1.24 && abs(p.x)<.166){
		vec2 navel=vec2(p.x,p.y-1.073);
		float trained=step(16.,mod(adornment,32.));
		float flat_belly=step(32.,mod(adornment,64.));
		float definition=mix(.06+(.16+.23*variation)*flat_belly,1.36+.35*variation,trained);
		float front=detail*smoothstep(.055,.115,p.z)*(1.-smoothstep(.13,.164,abs(p.x)));
		vec2 coord=navel*vec2(1.06-.12*variation,.97+.06*variation);
		vec4 anatomy=texture(abdomen_map,.5+coord/.32,mip_bias);
		// Convert rest-space slopes to a view-space surface gradient after skinning.
		vec3 dx=dFdx(VERTEX), dy=dFdy(VERTEX);
		vec3 u=cross(dy,NORMAL), v=cross(NORMAL,dx);
		float det=dot(dx,u);
		vec2 slope=(anatomy.rg-vec2(.502))*definition;
		vec2 pit=navel*vec2(1.16+.26*variation,.84);
		pit.x+=.16*navel.y;
		float cavity=length(pit);
		float dip=1.-smoothstep(.002,.011,cavity);
		float rim=1.-smoothstep(.0,.005,abs(cavity-.010));
		slope+=pit*85.*(dip-.16*rim);
		vec3 grad=u*dot(slope,dFdx(p.xy))+v*dot(slope,dFdy(p.xy));
		NORMAL=normalize(NORMAL-front*grad*sign(det)/max(abs(det),1e-10));
		float form=(.12*anatomy.b-.195*anatomy.a)*definition;
		float occlusion=.49*dip+.13*rim*clamp(navel.y*115.,-1.,1.);
		float seams=.19*smoothstep(1.178,1.219,p.y)+.16*(1.-smoothstep(.952,.992,p.y));
		tint*=1.+front*(form-occlusion-seams)*(OUTPUT_IS_SRGB?.58:1.);
		rough+=front*(.08*dip-.045*definition*anatomy.b);
		float tattoo=mod(adornment,4.0);
		float pierce=mod(floor(adornment/4.0),4.0);
		p.y+=.055;
		float ink=0.0;
		if(tattoo>0.5 && tattoo<1.5){
			vec2 q=vec2(p.x+0.052,p.y-1.154);
			ink=(1.0-smoothstep(.011,.014,length(q)))*smoothstep(.009,.013,length(q-vec2(.004,.003)));
		} else if(tattoo>1.5 && tattoo<2.5){
			vec2 q=vec2(p.x-0.047,p.y-1.117);
			float stem=abs(q.x-q.y*.54+.002*cos(q.y*110.));
			ink=(1.0-smoothstep(.0017,.0038,stem))*(1.0-smoothstep(.021,.027,abs(q.y)));
			for(int k=0;k<3;k++){
				float side=k==1?-1.:1.;
				float offset=(float(k)-1.)*.014;
				vec2 leaf=q-vec2(offset*.54+side*.007,offset);
				leaf.y-=side*leaf.x*.56;
				ink=max(ink,(1.0-smoothstep(.009,.013,length(leaf*vec2(.85,1.60))))*.94);
			}
		} else if(tattoo>2.5){
			vec2 q=vec2(p.x-0.074,p.y-1.115);
			float a=atan(q.y,q.x);
			float petal=abs(length(q)-(.014+.007*cos(a*5.0)));
			float core=1.-smoothstep(.002,.004,length(q));
			ink=core+(1.0-smoothstep(.0013,.0033,petal))*(1.0-smoothstep(.045,.056,length(q)));
			ink=max(ink,(1.0-smoothstep(.003,.005,abs(q.y+q.x*.44)))*(1.0-smoothstep(.034,.046,abs(q.x))));
		}
		tint=mix(tint,tint*vec3(.04,.085,.13)+vec3(.005,.009,.014),min(ink,1.)*detail*mix(.87,.98,step(1.5,tattoo)));
		float jewel=0.0;
		vec3 metal=vec3(.73,.83,.87);
		vec2 local=navel;
		if(pierce>0.5 && pierce<1.5){
			jewel=(1.0-smoothstep(.0011,.0024,abs(length(navel-vec2(0,-.006))-.0065)))*step(-.012,navel.y);
		} else if(pierce>1.5 && pierce<2.5){
			metal=vec3(.94,.53,.085);
			local.y+=navel.y>0.?-.007:.006;
			jewel=max(1.0-smoothstep(.003,.005,length(navel-vec2(0,.007))),1.0-smoothstep(.0035,.0054,length(navel+vec2(0,.006))));
		} else if(pierce>2.5){
			metal=vec3(.063,.51,.85);
			local.y+=.004;
			jewel=1.0-smoothstep(.005,.0075,abs(navel.x)+abs(navel.y+.004));
		}
		float shine=.5+.5*sin((local.x+local.y*.6)*620.);
		float sparkle=1.-smoothstep(.0004,.0023,length(local-vec2(.001,.0018)));
		vec3 facet=metal*(.32+shine*.84)+vec3(sparkle*.85);
		tint=mix(tint,facet,jewel*detail);
		EMISSION=facet*jewel*detail*.14;
		rough=mix(rough,.19,jewel);
		spec=mix(spec,.65,jewel);
	}

	ALBEDO=tint;
	ROUGHNESS=rough;
	SPECULAR=spec;
}
