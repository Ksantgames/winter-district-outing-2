shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D grain_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dust_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color;
uniform float handled : hint_range(0.,1.) = .30;
varying vec3 local_pos;
varying vec3 local_normal;
void vertex() { local_pos=VERTEX; local_normal=NORMAL; }

void fragment() {
	vec3 n=normalize(local_normal);
	vec3 an=abs(n);
	vec2 p=an.y>max(an.x,an.z) ? local_pos.xz : (an.x>an.z ? local_pos.zy : local_pos.xy);
	vec3 grain=texture(grain_map,p*3.1).rgb;
	float baked=texture(grain_map,p*.64+vec2(.16,.71)).b;
	float grease=handled*smoothstep(.34,.69,baked+.16*grain.b);
	float stipple=smoothstep(.26,.72,grain.r);
	vec3 dirt=texture(dust_map,p*vec2(1.34,.73)+vec2(.37,.12)).rgb;
	float settled=smoothstep(.18,.84,n.y)*smoothstep(.34,.68,.59*dirt.g+.41*baked)*(1.-grease*.83);
	float scratches=smoothstep(.62,.78,texture(grain_map,p*vec2(.85,16.)).r)
		*smoothstep(.57,.74,dirt.r+.18*handled);
	vec3 plastic=tint.rgb * (.78+.43*stipple+.25*baked+grease*.09);
	ALBEDO=mix(plastic,vec3(.098,.096,.088),settled*.18);
	ALBEDO+=vec3(.030,.029,.026)*scratches;
	ROUGHNESS=clamp(.76+.12*(1.-stipple)+.10*settled-.32*grease,.42,.95);
	SPECULAR=.26+.12*grease;

	// Micrometre-scale embossed vinyl. Screen derivatives give the correct normal
	// even on the imported areas with no tangent basis. Mips suppress distant grain.
	float h=(stipple-.5)*.00069*(1.-.49*grease)-scratches*.00011;
	vec3 dx=dFdx(VERTEX), dy=dFdy(VERTEX);
	vec3 across=cross(dy,NORMAL), along=cross(NORMAL,dx);
	float det=dot(dx,across);
	vec3 slope=(dFdx(h)*across+dFdy(h)*along)*sign(det)/max(abs(det),1e-8);
	NORMAL=normalize(NORMAL-clamp(slope,vec3(-.43),vec3(.43)));
}
