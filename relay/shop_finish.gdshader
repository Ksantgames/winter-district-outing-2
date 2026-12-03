shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://relay/shop_practicals.gdshaderinc"

uniform sampler2D printed : source_color, hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dirt : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D boards : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D ceramic : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D enamel_relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D enamel_finish : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D alloy_wear : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool has_paint_relief = false;
uniform bool kraft_has_scan = false;
uniform float alloy_grade = .65;
uniform float aperture_daylight = .6;
uniform int surface = 0; // 0 printed goods, 1 enamel, 2 alloy, 3 interior lining, 4 blue enamel, 5 ceiling tubes.
varying vec3 room;
varying vec3 orientation;
varying flat float press_run;

void vertex() {
	room = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - vec3(270.,3.335,-70.);
	orientation = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	press_run=fract(sin(dot(MODEL_MATRIX[3].xz,vec2(.703,1.377)))*931.13);
}

vec3 bump(vec3 p,vec3 norm,float relief) {
	vec3 dx=dFdx(p),dy=dFdy(p),rx=cross(dy,norm),ry=cross(norm,dx);
	float det=dot(dx,rx);
	return normalize(max(abs(det),.00000001)*norm-sign(det)*(dFdx(relief)*rx+dFdy(relief)*ry));
}

// Broken faces of exposed aggregate, with screen-space coverage on distant panels.
vec2 aggregate_chips(vec2 metres,float frequency) {
	vec2 grid=metres*frequency;
	vec2 cell=floor(grid);
	vec2 local=fract(grid);
	float aa=max(max(fwidth(grid.x),fwidth(grid.y)),.025);
	float peak=0.;
	float tone=0.;
	for(int i=-1;i<=1;i++) {
		for(int j=-1;j<=1;j++) {
			vec2 offset=vec2(float(i),float(j));
			float seed=fract(sin(dot(cell+offset,vec2(23.17,87.39)))*4731.39);
			vec2 q=local-offset-.19-.64*fract(vec2(seed*32.71,seed*78.23));
			q.x+=q.y*(seed-.5)*1.62;
			float radius=.075+fract(seed*13.46)*.25;
			float dist=max(abs(q.x)*.91+abs(q.y)*.45,abs(q.y)*1.26);
			float chip=1.-smoothstep(radius-aa*.37,radius+aa*.37,dist);
			tone+=chip*(fract(seed*31.29)-.44);
			peak+=chip;
		}
	}
	return vec2(tone,peak)*(1.-smoothstep(.76,1.55,aa));
}

void fragment() {
	vec3 printed_color = texture(printed,UV).rgb;
	vec3 n = normalize(orientation);
	vec2 p = abs(n.y) > .67 ? room.xz : vec2(abs(n.z) > abs(n.x) ? room.x : room.z, room.y);
	float stain = texture(dirt,p*vec2(.73,.38)).g;
	float pits = texture(dirt,p*4.6+vec2(.21,.76)).g;
	float runs = texture(dirt,p*vec2(4.7,.28)+vec2(.76,.19)).g;
	float foot = 1.0-smoothstep(.04,.67,room.y);
	if (surface == 0) {
		vec2 sku=floor(UV*4.);
		float edition=mod(floor(press_run*5.)+sku.x+sku.y*2.,3.);
		printed_color=texture(printed,vec2(UV.x,(UV.y+edition)/3.)).rgb;
		float paper = dot(printed_color,vec3(.2126,.7152,.0722));
		ALBEDO = clamp(mix(vec3(paper),printed_color,1.14),vec3(.006),vec3(.87));
		ROUGHNESS = clamp(.40+.23*stain+.15*smoothstep(.30,.64,paper),.35,.86);
		SPECULAR = .32;
		NORMAL=bump(VERTEX,NORMAL, .00043*(pits+paper*.30));
	} else if (surface==11) {
		// Crushed stone panels below the storefront sill, with flush vertical joints.
		vec2 aggregate_uv=p*vec2(.80,.94);
		vec3 aggregate=texture(printed,aggregate_uv).rgb;
		float pebble=dot(aggregate,vec3(.30,.57,.13));
		float joint=abs(fract((room.x+.35)/1.64+.5)-.5)*1.64;
		float reveal=1.-smoothstep(.0012,.0038+fwidth(p.x),joint);
		float boot_dirt=(1.-smoothstep(.045,.31,room.y))*(.21+.53*runs);
		vec2 stones=aggregate_chips(p,34.);
		vec2 grit=aggregate_chips(p+vec2(3.1,-.86),89.);
		vec3 mortar=vec3(.347,.327,.289)+aggregate*.47+(pits-.5)*.24;
		ALBEDO=mix(mortar+stones.x*vec3(.53,.49,.42)+grit.x*.31,
			vec3(.112,.101,.084),clamp(reveal*.65+boot_dirt,0.,.77));
		ROUGHNESS=.72+.18*stain;
		NORMAL=bump(VERTEX,NORMAL,pebble*.006+pits*.0014+stones.y*.0014-grit.y*.00085-reveal*.0014);
	} else if (surface>=8 && surface<=10) {
		bool frame=surface==8;
		bool bead=surface==9;
		vec3 world=room+vec3(270.,3.335,-70.);
		vec3 wear_map=texture(alloy_wear,p*vec2(.85,1.43)).rgb;
		vec3 steel=texture(alloy_wear,p*vec2(.34,3.54)+vec2(.27,.31)).rgb;
		float wear=clamp(wear_map.g*.60+wear_map.b*.66+(1.-steel.r)*.18,0.,.78);
		vec3 metal=frame?vec3(.027,.073,.116):(bead?vec3(.54,.60,.59):vec3(.48,.445,.390));
		ALBEDO=metal*(.77+.45*wear_map.r+.11*steel.r);
		if(frame) {
			ALBEDO=mix(ALBEDO,vec3(.123,.133,.125),smoothstep(.43,.64,wear)*.49);
			if(room.y>2.90 && abs(n.z)>.60) {
				float stock=texture(dirt,p*vec2(1.3,1.6)).g;
				ALBEDO*=.71+.72*stock;
				ALBEDO+=vec3(.004,.012,.020);
			}
		} else {
			ALBEDO=mix(ALBEDO,vec3(.205,.194,.164),wear*.43);
		}
		ROUGHNESS=clamp((frame?.40:(bead?.24:.29))+(bead?.28:.22)*wear,.24,.68);
		METALLIC=frame?.47:(bead?.84:.68);
		NORMAL=bump(VERTEX,NORMAL,wear_map.r*.00059+steel.r*.00027-wear_map.g*.00064);
		vec3 normal=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
		vec3 view_ray=normalize(world-CAMERA_POSITION_WORLD);
		vec3 reflected=reflect(view_ray,normal);
		float fresnel=pow(1.-clamp(abs(dot(view_ray,normal)),0.,1.),2.);
		vec3 tubes_reflected=ceiling_reflection(world,reflected,ROUGHNESS);
		vec3 bounce=shop_aperture(room,reflected,ROUGHNESS,aperture_daylight);
		// The exposed rolled bead has a small interior diffuse/glossy shoulder between the sharp tube reflections.
		float warm_wash=0.;
		for(int i=0;i<6;i++) {
			vec3 delta=tubes[i].xyz-world;
			float distance2=max(dot(delta,delta),.03);
			warm_wash+=tubes[i].w*max(dot(normal,delta*inversesqrt(distance2)),0.)/(1.+.42*distance2);
		}
		EMISSION=soft_glint(tubes_reflected*(frame?.22:.50)+bounce*(frame?.10:.36)
			+cold_strip_reflection(world,reflected,ROUGHNESS)*(frame?.08:.23))
			*(.63+.48*fresnel)*(1.-.53*wear);
		EMISSION+=vec3(.54,.39,.25)*warm_wash*(frame?.068:(bead?.24:.10));
		SPECULAR=.29;
	} else if (surface==7) {
		vec3 board=texture(alloy_wear,p*vec2(2.2,3.8)).rgb;
		float crease=.5+.5*cos(p.x*1630.+(stain-.5)*8.);
		crease=mix(crease,.5,smoothstep(.0008,.003,fwidth(p.x)));
		vec3 kraft=mix(vec3(.29,.183,.105),vec3(.55,.38,.236),clamp(board.r*1.42-.22,0.,1.));
		ALBEDO=(kraft_has_scan?mix(kraft,printed_color,.71):kraft)*(.91+.074*crease)*(1.-.12*runs);
		ROUGHNESS=.88+.085*board.r;
		NORMAL=bump(VERTEX,NORMAL,.00075*(.48*crease+board.r)+stain*.00052);
	} else if (surface==6) {
		// Backboards are punched and folded in panels; mounting holes close up naturally in the distance.
		vec2 holes=vec2(room.z*23.,room.y*20.);
		vec2 h=(fract(holes)-.5)*vec2(.04348,.050);
		float aa=max(max(fwidth(p.x),fwidth(p.y)),.00045);
		float hole=1.-smoothstep(.004-aa*.42,.004+aa*.65,length(h));
		float lip=1.-smoothstep(.001,.002+aa,abs(length(h)-.006));
		float joint=abs(fract(room.z/1.04+.5)-.5)*1.04;
		float press=1.-smoothstep(.001,.013+aa,joint);
		vec3 grain=texture(alloy_wear,p*.91).rgb;
		ALBEDO=mix(vec3(.31,.336,.324)*(.84+.23*grain.r+.13*stain),vec3(.035,.045,.045),max(hole*.88,press*.61));
		ALBEDO+=lip*.047;
		ROUGHNESS=.51+.23*stain+.12*grain.b;
		METALLIC=.28+.17*lip;
		NORMAL=bump(VERTEX,NORMAL,.0011*grain.r+lip*.0007-hole*.002-press*.0025);
	} else if (surface == 3) {
		float relief=0.;
		float polish=.21;
		float inward = dot(n.xz, -normalize(room.xz+vec2(.001)));
		bool interior = n.y < -.65 || inward > .10;
		if (!interior) {
			ALBEDO = printed_color;
		} else {
			float grain = dot(printed_color,vec3(.299,.587,.114));
			if (n.y < -.65) {
				float board = room.x/.203;
				float seam = smoothstep(.47-max(fwidth(board),.007)*.5,.494+fwidth(board)*.5,abs(fract(board)-.5));
				float stock=fract(sin(floor(board)*13.39)*1217.3);
				vec2 plank=room.xz*vec2(.57,.45)+vec2(0.,stock*2.7);
				vec3 timber=texture(boards,plank).rgb;
				float fibre=dot(timber,vec3(.32,.54,.14));
				ALBEDO = mix(vec3(.156,.129,.100),timber*.78,.48)
					*mix(.89,1.12,stock)*(1.-.58*seam);
				polish=clamp(.42-.24*stain+.08*grain-seam*.30,.08,.46);
				relief=.0035*fibre-.0018*seam;
				vec3 world=room+vec3(270.,3.335,-70.);
				vec3 lamp_bounce=vec3(0.);
				for (int i=0;i<6;i++) {
					vec2 delta=world.xz-tubes[i].xz;
					delta.x=max(abs(delta.x)-.785,0.);
					float dist2=dot(delta,delta);
					lamp_bounce+=tube_colors[i].rgb*tubes[i].w/(1.+dist2*15.);
				}
				EMISSION=lamp_bounce*.26*(.46+fibre)*(1.-.60*seam);
			} else {
				vec2 tile = p/vec2(.49,.39);
				vec2 aa = max(fwidth(tile),vec2(.001));
				vec2 edge = smoothstep(vec2(.486)-aa*.5,vec2(.495)+aa*.5,abs(fract(tile)-.5));
				float joint = max(edge.x,edge.y);
				float batch=fract(sin(dot(floor(tile),vec2(12.7,35.9)))*8203.);
				vec3 speckle=texture(ceramic,p*1.31+vec2(batch*.1)).rgb;
				vec3 glaze = (vec3(.235,.218,.193)+speckle*.40)*(.81+.47*stain)*mix(.89,1.10,batch);
				float splash = smoothstep(.42,.77,stain*.54+runs*.46)*(.20+.63*foot);
				ALBEDO = mix(glaze,vec3(.127,.096,.073),clamp(joint*.67+splash,0.,.86));
				relief=speckle.g*.004+stain*.0016-joint*.002;
				polish=.53-.22*joint-.28*splash;
			}
		}
		ROUGHNESS = .79-polish*.65+.080*runs;
		SPECULAR = n.y<-.65 ? .16 : .27;
		vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
		vec3 cx=cross(dy,NORMAL),cy=cross(NORMAL,dx);
		float det=dot(dx,cx);
		NORMAL=normalize(max(abs(det),.00000001)*NORMAL
				-sign(det)*(dFdx(relief)*cx+dFdy(relief)*cy));
		if(interior){
			vec3 world=room+vec3(270.,3.335,-70.);
			vec3 wn=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
			vec3 ray=reflect(normalize(world-CAMERA_POSITION_WORLD),wn);
			float sheen=(n.y<-.65?.27:.33)*polish;
			EMISSION+=soft_glint(ceiling_reflection(world,ray,ROUGHNESS)+
				cold_strip_reflection(world,ray,ROUGHNESS)*.36+
				shop_aperture(room,ray,ROUGHNESS,aperture_daylight)*.30)*sheen;
		}
	} else if (surface == 5) {
		vec3 tube = room.x > 5. && room.z > 0. ? vec3(.81,.84,.83) : vec3(1.,.72,.46);
		float strength = room.x < -5. ? .73 : (room.x > 5. ? .46 : .97);
		if(room.y>3.1 && room.y<3.26) {
			vec3 world=room+vec3(270.,3.335,-70.);
			for(int i=0;i<6;i++) {
				if(distance(world.xz,tubes[i].xz)<.87) {
					tube=mix(tube_colors[i].rgb,vec3(1.,.945,.84),.51);
					strength=tubes[i].w;
				}
			}
		}
		ALBEDO = tube*.43;
		EMISSION = tube*strength*7.9;
		ROUGHNESS = .64;
		SPECULAR = .10;
	} else {
		float lip = 1.-smoothstep(.025,.092,abs(fract((room.y-.19)/.409+.5)-.5)*.409);
		float wear = smoothstep(.53,.70,stain*.30+runs*.29+pits*.41+.14*foot+.045*lip);
		float chips = smoothstep(.57,.72,pits+.077*runs)*smoothstep(.46,.69,stain+.12*foot+.064*lip);
		vec3 marks=texture(alloy_wear,p*vec2(1.13,.91)).rgb;
		vec3 world=room+vec3(270.,3.335,-70.);
		if (surface == 2) {
			float sweep=texture(alloy_wear,p*vec2(.58,2.1)+vec2(.17)).r;
			float tarnish=clamp(wear*.54+marks.b*.91,0.,.77);
			vec3 zinc=mix(vec3(.152,.163,.166),vec3(.51,.55,.548),alloy_grade);
			ALBEDO=mix(zinc*(.67+.40*marks.r+.24*sweep),vec3(.182,.150,.107),tarnish*.73);
			ROUGHNESS=clamp(.29+.21*(1.-alloy_grade)+.28*tarnish+.12*(1.-sweep)+.20*marks.g,.29,.81);
			METALLIC=(.60+.31*alloy_grade)*(1.-tarnish*.28);
			NORMAL=bump(VERTEX,NORMAL,(marks.r-.44)*.0011-marks.g*.00088+runs*.0028);
			vec3 wn=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
			vec3 ray=reflect(normalize(world-CAMERA_POSITION_WORLD),wn);
			EMISSION=soft_glint(ceiling_reflection(world,ray,ROUGHNESS)+
				cold_strip_reflection(world,ray,ROUGHNESS)*.38+
				shop_aperture(room,ray,ROUGHNESS,aperture_daylight)*.43)*
				(.10+.38*alloy_grade)*(1.-tarnish*.65);
		} else {
			vec3 tint = surface == 4 ? vec3(.39,.52,.70) : vec3(.80,.86,.86);
			vec3 paint = printed_color*tint*(.76+.32*stain+.12*marks.r);
			ALBEDO = mix(paint,vec3(.147,.072,.036),clamp(wear*.40+chips*.80,0.,.92));
			ROUGHNESS = min(.94,.50+.19*runs+.26*wear);
			METALLIC = mix(.13,.25,chips);
			if (has_paint_relief) {
				vec3 coat=texture(enamel_finish,UV).rgb;
				ROUGHNESS=clamp(mix(ROUGHNESS,coat.g,.69),.23,.92);
				METALLIC=mix(METALLIC,coat.b,.56);
				NORMAL_MAP=texture(enamel_relief,UV).rgb;
				NORMAL_MAP_DEPTH=.71;
			}
			ALBEDO=mix(ALBEDO,vec3(.136,.102,.069),marks.g*(.24+.32*wear));
			vec3 ray=reflect(normalize(world-CAMERA_POSITION_WORLD),n);
			EMISSION=soft_glint(ceiling_reflection(world,ray,ROUGHNESS))*(.024+.038*lip)*(1.-wear*.59);
		}
		SPECULAR = .24;
	}
}
