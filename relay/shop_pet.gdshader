shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://relay/shop_practicals.gdshaderinc"

uniform vec4 drink : source_color = vec4(.49,.65,.71,1.);
uniform float opacity : hint_range(0,1) = .30;
uniform float aperture_daylight = .6;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}

void fragment() {
	vec3 normal=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	vec3 incident=normalize(world-CAMERA_POSITION_WORLD);
	float incidence=clamp(-dot(normal,incident),0.,1.);
	float edge=pow(1.-incidence,2.);
	float fresnel=.037+.40*pow(1.-incidence,4.);
	ALBEDO=drink.rgb*.69;
	ROUGHNESS=mix(.14,.26,edge);
	SPECULAR=.46;
	// Most of the light passes through the thin front wall. The shoulder
	// and ribs reflect the actual shop tubes at grazing angles.
	ALPHA=clamp(opacity+.23*edge,.12,.76);
	vec3 ray=reflect(incident,normal);
	vec3 room=world-vec3(270.,3.335,-70.);
	vec3 mirrors=cold_strip_reflection(world,ray,ROUGHNESS)*.73
		+ceiling_reflection(world,ray,ROUGHNESS)*.57
		+shop_aperture(room,ray,ROUGHNESS,aperture_daylight)*.36;
	EMISSION=soft_glint(mirrors)*fresnel/max(ALPHA,.30);
}
