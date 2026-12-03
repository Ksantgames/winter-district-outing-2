shader_type spatial;
#include "res://relay/winter_crust.gdshaderinc"
#include "res://relay/snow_impressions.gdshaderinc"
uniform sampler2D snow : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D loam : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_position;
void vertex() { world_position=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment() {
	vec2 soil_uv = UV*.47 + vec2(.092*sin(UV.y*.43),.061*sin(UV.y*.68+UV.x));
	vec3 earth = texture(loam, soil_uv).rgb;
	vec3 crystals = texture(snow, UV*.65).rgb;
	float drift = .5+.5*sin(UV.y*.24+sin(UV.y*.46+UV.x)*.83+UV.x*2.6);
	vec2 p=world_position.xz;
	vec4 crust_detail=winter_crust(p);
	float compact = clamp(.13+.74*sqrt(COLOR.r)+COLOR.g*.31+.12*drift,0.,1.);
	float edge=1.-smoothstep(1.63,3.37,abs(UV.x)+.20*crust_detail.b+.085*sin(UV.y*2.7));
	compact*=edge;
	float grit = dot(earth,vec3(.27,.58,.15));
	float crust = smoothstep(.27,.58,grit+.29*(1.-compact));
	vec3 frozen=wind_packed_snow(p,texture(snow,p*.23).rgb,crust_detail);
	float pushup=smoothstep(.16,.7,crust_detail.b+grit*.44)*(.42+.35*drift);
	float tread=abs(fract(UV.y*3.35+.60*abs(UV.x)*sign(UV.x))-.5);
	float imprint=(1.-smoothstep(.07,.18,tread))*(1.-smoothstep(.055,.14,fwidth(UV.y*3.35)))*COLOR.r;
	float exposed=clamp(compact*(.84+.54*grit)-.24*pushup+.15*imprint,0.,1.);
	ALBEDO=mix(frozen,earth*(.94+.14*drift),exposed);
	float ice=smoothstep(.18,.87,COLOR.r*.69+COLOR.g*.28+COLOR.b*.24+.28*(1.-crust_detail.b));
	ROUGHNESS=mix(.88-.17*crust_detail.a,.19+.21*crust_detail.a,ice);
	SPECULAR=mix(.28,.52,ice);
	vec2 detail = (texture(relief, UV*.47).xy*2.-1.)*(.34-.14*compact);
	detail+=crust_detail.rg*(1.12-.69*ice);
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX)*vec3(detail.x,0.,detail.y));
	settle_bootprint(p,(1.-exposed)*(1.-ice*.65),mat3(VIEW_MATRIX),ALBEDO,NORMAL,ROUGHNESS);
	float apron=(1.-COLOR.a)*(1.-smoothstep(2.9,3.54,abs(UV.x)));
	ALBEDO=mix(ALBEDO,texture(paving,p*.46).rgb*.66,apron);
	ROUGHNESS=mix(ROUGHNESS,.79,apron);
	SPECULAR=mix(SPECULAR,.26,apron);
}
