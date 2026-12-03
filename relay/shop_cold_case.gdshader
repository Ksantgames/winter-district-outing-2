shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://relay/shop_practicals.gdshaderinc"

uniform int finish = 0; // Wrapper, anodised surround, stainless, shelf, liner, LED.
uniform float power = 1.;
uniform float residue = .5;
uniform bool broken_door = false;
uniform sampler2D labels : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D brushed : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float aperture_daylight = .6;
varying vec3 p;
varying vec3 world;
varying vec3 local_n;
varying flat float edition;

void vertex() {
	p=VERTEX;
	local_n=NORMAL;
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	edition=step(.51,fract(sin(dot(MODEL_MATRIX[3].xz,vec2(.703,1.377)))*931.13));
}

vec3 strip_and_window(vec3 start,vec3 ray,float roughness) {
	vec3 room=start-vec3(270.,3.335,-70.);
	return soft_glint(ceiling_reflection(start,ray,roughness)+cold_strip_reflection(start,ray,roughness)
		+shop_aperture(room,ray,roughness,aperture_daylight)*.74);
}

float line(float distance_to_line,float radius,float pixel) {
	return 1.-smoothstep(max(radius-pixel*.53,0.),radius+pixel*.53,abs(distance_to_line));
}

void fragment() {
	vec3 color=vec3(0.);
	float rough=.65;
	vec3 ln=normalize(local_n);
	vec2 metric=abs(ln.y)>.75?p.xz:vec2(abs(ln.z)>.51?p.x:p.z,p.y);
	vec3 finish_map=texture(brushed,metric*vec2(.93,1.82)+vec2(residue*.47)).rgb;
	float brushing=finish_map.r;
	float scratches=finish_map.g;
	float grease=finish_map.b;
	if(finish==0) {
		// The lathed can faces wind clockwise from above. Its Blender wrap runs
		// in the opposite direction to the front planes of cartons and bottles.
		vec2 printed=UV;
		if(printed.y<.25) { printed.x=(floor(UV.x*4.)+1.-fract(UV.x*4.))*.25; }
		vec2 uv=vec2(printed.x,(printed.y+edition)*.5);
		vec3 ink=textureGrad(labels,uv,dFdx(uv)*.93,dFdy(uv)*.93).rgb;
		float paper=dot(ink,vec3(.21,.72,.07));
		color=ink*(.91+.105*brushing);
		float lacquer=printed.y<.25?.83:(printed.y>.75?.68:.34);
		rough=mix(.36,.60,smoothstep(.15,.64,paper))+.06*grease;
		SPECULAR=.26+.17*lacquer;
		// Diffuse transfer from the real strip above each compartment. Printed
		// caps and foil pick up a second, view-dependent narrow highlight.
		float door=clamp(round(p.x/.79),-1.,1.);
		float supply=broken_door && abs(door)<.5 ? power*.21:power;
		float lamp_x=clamp(p.x,door*.79-.34,door*.79+.34);
		vec3 to_strip=vec3(lamp_x,2.174,.23)-p;
		float r2=max(.02,dot(to_strip,to_strip));
		float upper=max(0.,dot(ln,to_strip*inversesqrt(r2)));
		float near_strip=1./(.82+.94*r2);
		vec3 facing=normalize(CAMERA_POSITION_WORLD-world);
		vec3 bounced=reflect(-facing,normalize(mat3(INV_VIEW_MATRIX)*NORMAL));
		vec3 highlight=strip_and_window(world,bounced,rough);
		EMISSION=color*vec3(.86,.95,1.)*supply*(.21+.83*near_strip*(.33+.67*upper))
			+highlight*(.019+.061*lacquer);
	} else if(finish==5) {
		float supply=broken_door && abs(p.x)<.39 ? .012:power;
		float vertical=smoothstep(.08,.22,abs(p.y-2.174));
		color=vec3(.46,.51,.51)*(.33+.5*supply);
		EMISSION=mix(vec3(.83,.89,.92),vec3(.63,.86,1.),clamp(supply*1.2,0.,1.))
			*supply*mix(2.24,2.88,vertical);
		rough=.43;
	} else {
		bool liner=finish==4;
		bool shelf=finish==3;
		bool vent=p.y<.245 && p.z>.40;
		bool trim=p.y>.25 && p.y<2.25 && p.z>.36 && !liner;
		float px=max(max(fwidth(p.x),fwidth(p.y)),.00045);
		float tarnish=clamp(grease*.81+scratches*.41+(1.-brushing)*.24,0.,.85);
		float foot=1.-smoothstep(.030,.33,p.y);
		vec3 oxide=vec3(.090,.076,.061);
		float profile=0.;
		float recess=0.;
		float scuff=0.;
		if(vent) {
			float rib=mod(p.x+1.117+.0315,.063)-.0315;
			profile=line(rib+.010,.0027,px)*step(.096,p.y)*step(p.y,.222);
			scuff=line(p.y-.103,.003,px)*smoothstep(.43,.69,brushing);
		} else if(trim) {
			// The surround is rolled along both axes. Coordinates follow an open door, too.
			float hinge=floor(p.x/.79+.5)*.79-.38;
			vec2 axis=normalize(vec2(max(abs(ln.z),.001),-ln.x*sign(ln.z)));
			float across=dot(p.xz-vec2(hinge,.408),axis);
			float stile=min(abs(across),abs(.761-across));
			float rail=min(abs(p.y-.294),abs(2.214-p.y));
			float cross_section=min(stile,rail);
			profile=line(cross_section-.014,.0021,px);
			recess=line(cross_section-.005,.0020,px);
		} else if(p.y>2.23 && p.z>.35) {
			profile=line(p.y-2.249,.0038,px)+.65*line(p.y-2.464,.0026,px);
			recess=line(p.y-2.257,.0035,px);
		} else if(shelf) {
			float above=mod(p.y-.385+.222,.444)-.222;
			profile=line(above+.004,.0019,px)*smoothstep(.285,.309,p.z);
		}
		if(liner) {
			float behind=smoothstep(.09,.26,-p.z);
			// The back plate sits in the shadow of each wire shelf. Its pressed air return
			// runs along the rear only, clear of the separate black compressor toe and hinges.
			float gap=mod(p.y-.385,.444);
			float bounce=.77+.23*smoothstep(.010,.125,min(gap,.444-gap));
			float fluting=.5+.5*cos(p.x*45.+.08*sin(p.y*8.6));
			float band=1.-smoothstep(.040,.075,abs(p.y-2.00));
			vec2 vent_uv=vec2(mod(p.x+.030,.060)-.030,mod(p.y+.012,.024)-.012);
			float slot=line(length(vec2(max(abs(vent_uv.x)-.009,0.),vent_uv.y)),.0025,px);
			color=mix(vec3(.035,.042,.044),vec3(.033,.048,.051)*bounce*(.87+.22*fluting),behind)
				*(.69+.66*brushing)*(1.-slot*band*behind*.67);
			color*=1.-.39*foot;
			rough=.57+.21*tarnish;
			METALLIC=.16;
		} else {
			vec3 base=shelf?vec3(.39,.424,.415):(finish==2?vec3(.43,.462,.454):vec3(.27,.302,.303));
			if(vent) { base=vec3(.21,.240,.24); }
			color=mix(base*(.73+.54*brushing),oxide,tarnish*(.46+.33*foot));
			color=mix(color,vec3(.72,.76,.75),clamp(profile*.79+scuff*.46,0.,1.));
			color*=1.-.55*recess;
			rough=clamp(.29+.45*tarnish+.15*(1.-brushing)-.10*profile,.26,.81);
			METALLIC=shelf?.46:.79;
		}
		// Sub-millimetre dings and the pressed bead change the reflected ray on the sheet itself.
		float relief=brushing*.0009-scratches*.00065+profile*.00075-recess*.00045;
		vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX),cx=cross(dy,NORMAL),cy=cross(NORMAL,dx);
		float det=dot(dx,cx);
		NORMAL=normalize(max(abs(det),.00000001)*NORMAL-sign(det)*(dFdx(relief)*cx+dFdy(relief)*cy));
		vec3 wn=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
		vec3 ray=reflect(normalize(world-CAMERA_POSITION_WORLD),wn);
		vec3 env=strip_and_window(world,ray,rough);
		float grazing=1.-abs(dot(wn,normalize(world-CAMERA_POSITION_WORLD)));
		EMISSION=env*(liner?.035:(shelf?.18:.26))*(.67+.55*grazing+.48*profile)*(1.-.66*tarnish);
		SPECULAR=liner?.20:.32;
	}
	ALBEDO=color;
	ROUGHNESS=rough;
}
