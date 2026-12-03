shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
#include "res://relay/shop_practicals.gdshaderinc"

uniform sampler2D film : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D shelf_views : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform vec4 aisles[3];
uniform float aperture_daylight=0.6;
uniform float residue : hint_range(0,1) = .5;
uniform bool shopfront = false;
varying vec3 world;
varying vec3 case_position;
varying vec3 case_normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	case_position=VERTEX;
	case_normal=NORMAL;
}

vec3 reflected_shop(vec3 room,vec3 ray,float dust) {
	bool front=ray.z>0.;
	float wall=(front?6.:-6.)-room.z;
	float travel=wall/(abs(ray.z)<.0001?.0001:ray.z);
	vec2 hit=room.xy+ray.xy*travel;
	vec2 centre=front?vec2(0.,1.825):vec2(7.,1.31);
	vec2 extent=front?vec2(10.80,1.04):vec2(1.10,1.31);
	vec2 edge=extent-abs(hit-centre);
	float soft=min(.29,.048+.010*abs(travel)+dust*.11);
	float opening=smoothstep(-soft,soft,min(edge.x,edge.y))*step(.02,travel)
		*(1.-smoothstep(8.,18.,travel));
	float mullion=front?smoothstep(.018,.087,abs(fract((hit.x+.20)/1.62)-.5)*1.62):1.;
	float horizon=smoothstep(.46,2.50,hit.y);
	vec3 sky=mix(vec3(.26,.31,.36),vec3(.70,.80,.95),horizon)
		*mix(front?.36:.12,1.19,aperture_daylight);
	vec3 result=sky*opening*mix(.18,1.,mullion);
	float nearest=32.;
	vec2 inv=1./(vec2(ray.x>=0.?1.:-1.,ray.z>=0.?1.:-1.)*max(abs(ray.xz),vec2(.0001)));
	for (int i=0;i<3;i++) {
		vec2 a=(aisles[i].xy-aisles[i].zw-world.xz)*inv;
		vec2 b=(aisles[i].xy+aisles[i].zw-world.xz)*inv;
		vec2 entry=min(a,b),leave=max(a,b);
		float distance=max(entry.x,entry.y);
		float h=room.y+ray.y*distance;
		if (distance<.02 || distance>nearest || distance>min(leave.x,leave.y) || h<0. || h>2.45) {
			continue;
		}
		vec2 pos=world.xz+ray.xz*distance-aisles[i].xy;
		bool flank=entry.x>entry.y;
		float cell=flank?(ray.x>0.?0.:1.):(ray.z<0.?2.:3.);
		float across=flank?pos.y*sign(ray.x):-pos.x*sign(ray.z);
		vec2 uv=(vec2(cell,float(i))+vec2(.5+across/5.20,1.-h/2.60))/vec2(4.,3.);
		vec4 merchandise=textureLod(shelf_views,uv,min(3.2,1.0+dust*2.7+distance*.065));
		if (merchandise.a>.15) {
			result=mix(result,merchandise.rgb*vec3(1.12,1.04,.99)*1.42,merchandise.a);
			nearest=distance;
		}
	}
	return result;
}

void fragment() {
	vec3 room=world-vec3(270.,3.335,-70.);
	float along=(abs(room.x)>9.4 && !shopfront) || (shopfront && room.x<-10.8 && abs(room.z)<5.65) ? room.z : room.x;
	float pane_width=shopfront ? 1.53 : .79;
	float pane=floor((along+.395)/pane_width);
	vec2 metric=vec2(fract((along+.395)/pane_width),room.y/1.94);
	vec2 offset=vec2(fract(sin(pane*12.7)*3246.),fract(cos(pane*5.45)*829.));
	vec3 marks=texture(film,metric+offset).rgb;
	float rim=1.-smoothstep(.007,.14,min(metric.x,1.-metric.x));
	float toe_mist=1.-smoothstep(.18,.69,room.y);
	float dust=clamp(marks.r*1.25+marks.g*.78+marks.b*.27+rim*.13+toe_mist*.11,0.,1.);
	dust*=mix(.48,1.,residue)*(shopfront ? .59 : 1.);
	vec3 wn=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	vec3 incident=normalize(world-CAMERA_POSITION_WORLD);
	vec3 ray=reflect(incident,wn);
	float fresnel=pow(1.-clamp(abs(dot(wn,incident)),0.,1.),4.);
	float gasket=0.;
	float bevel=0.;
	if (!shopfront) {
		float hinge=floor(case_position.x/.79+.5)*.79-.38;
		vec2 tangent=normalize(vec2(max(abs(case_normal.z),.001),-case_normal.x*sign(case_normal.z)));
		float from_hinge=dot(case_position.xz-vec2(hinge,.408),tangent);
		float to_edge=min(.357-abs(from_hinge-.38),.935-abs(case_position.y-1.255));
		float aa=max(fwidth(to_edge),.0008);
		gasket=1.-smoothstep(.006-aa*.5,.014+aa*.5,to_edge);
		bevel=1.-smoothstep(.001,.005+aa,abs(to_edge-.014));
		// The perimeter retains condensation. The wiped clear centre transmits the cartons behind it.
		vec2 glass_uv=vec2((from_hinge-.023)/.714,(2.190-case_position.y)/1.870);
		vec3 wipe=texture(film,glass_uv+offset*.71).rgb;
		float cold_edge=1.-smoothstep(.015,.115,to_edge);
		dust=(wipe.r*(1.12+.66*cold_edge)+wipe.g*.79+wipe.b*(.021+.42*cold_edge))
			*(.62+.72*residue)+cold_edge*.018;
		vec2 metric_glass=glass_uv*vec2(.714,1.870);
		vec2 cell=metric_glass/vec2(.056,.076)+offset*43.;
		float seed=fract(sin(dot(floor(cell),vec2(41.47,73.33)))*4189.7);
		vec2 shift=vec2(fract(seed*51.92),fract(seed*37.61));
		vec2 bead=(fract(cell)-(.27+.46*shift))*vec2(.056,.076);
		float radius=.0011+.0030*shift.x;
		float edge=length(bead*vec2(1.,.79));
		float aa_drop=clamp(fwidth(edge),.0004,.007);
		float crescent=1.-smoothstep(.00045,.0011+aa_drop,abs(edge-radius));
		float sparse=step(.921-cold_edge*.16,seed);
		dust+=crescent*sparse*(1.-smoothstep(.006,.011,fwidth(metric_glass.x)))*(.30+.24*residue);
		// Fingers touch the pane beside the handle. Smudges stay on that door when viewed obliquely.
		vec2 grip=vec2(from_hinge-.614,case_position.y-(1.14+.12*offset.y));
		float contact=0.;
		for(int j=0;j<4;j++) {
			float f=float(j);
			vec2 phalanx=(grip-vec2(f*.012-.019,.030*cos(f*.80)-.012*f))/vec2(.011+.002*f,.024);
			phalanx.x+=phalanx.y*.27;
			float distance=length(phalanx);
			float ridge=mix(.48+.19*cos(distance*33.),.48,smoothstep(.04,.31,fwidth(distance)));
			contact+=ridge*(1.-smoothstep(.41,1.15,distance));
		}
		dust+=contact*.18*(.38+.62*residue);
	}
	ALPHA=mix(clamp(.06+fresnel*.34+dust*.43,.06,.52),.91,gasket);
	ALBEDO=mix(vec3(.091,.126,.133),vec3(.59,.55,.44),dust);
	ALBEDO=mix(ALBEDO,vec3(.035,.045,.047)+vec3(.089)*bevel,gasket);
	ROUGHNESS=clamp(.34+.36*dust,.34,.68);
	SPECULAR=.19;
	if (!shopfront) {
		ALPHA=mix(clamp(.025+fresnel*.24+dust*.46,.025,.51),.90,gasket);
		ALBEDO=mix(vec3(.052,.085,.084),vec3(.39,.412,.362),clamp(dust*1.83,0.,1.));
		ALBEDO=mix(ALBEDO,vec3(.030,.043,.045)+vec3(.102)*bevel,gasket);
		ROUGHNESS=clamp(.29+.38*dust,.29,.63);
		SPECULAR=.17;
	}
	// A viewer outside looks through the front pane at the tubes. Only the
	// inside face can reflect the interior, and the glazing transmits most light.
	if (!shopfront || CAMERA_POSITION_WORLD.z < world.z) {
		vec3 reflected_light=ceiling_reflection(world,ray,ROUGHNESS)*.68
			+cold_strip_reflection(world,ray,ROUGHNESS)*.31;
		if (!shopfront) {
			reflected_light+=reflected_shop(room,ray,dust)*(.17+.22*fresnel);
		}
		float reflectance=(.031+.15*fresnel)*(1.-gasket);
		EMISSION=soft_glint(reflected_light)*reflectance/max(.26,ALPHA);
	}
}
