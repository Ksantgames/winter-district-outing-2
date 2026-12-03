shader_type spatial;

uniform sampler2D weather_tex : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 body_position;
varying vec3 body_normal;

void vertex() {
	body_position = VERTEX;
	body_normal = NORMAL;
}

void fragment() {
	vec3 at = body_position;
	float side = abs(normalize(body_normal).x);
	float grit = texture(weather_tex,vec2(at.z*2.1,at.y*5.4)+vec2(0.19,0.07)).g;
	float vertical_streaks = texture(weather_tex,vec2(at.z*3.9,at.y*0.72)).g;
	float lower_body = 1.0-smoothstep(0.32,0.69,at.y);
	float wheel_distance = min(abs(at.z-1.228),abs(at.z+1.228));
	float wheel_spray = (1.0-smoothstep(0.20,0.90,wheel_distance))*(1.0-smoothstep(0.47,0.79,at.y));
	float salt = side * clamp(lower_body*0.44+wheel_spray*0.50,0.0,1.0);
	salt *= smoothstep(0.25,0.81,grit*0.57+vertical_streaks*0.43);
	float micrograin = texture(weather_tex,at.xz*10.7+at.y*2.7).r;
	vec3 steel_blue = vec3(0.46,0.54,0.60)*(0.93+0.12*micrograin);
	vec3 oxidized_salt = vec3(0.54,0.52,0.47)*(0.64+0.43*grit);
	ALBEDO = mix(steel_blue, oxidized_salt, salt);
	ROUGHNESS = 0.34 + salt*0.45 + micrograin*0.052;
	METALLIC = mix(0.51,0.08,salt);
	SPECULAR = 0.44;
	CLEARCOAT = 0.56*(1.0-salt);
	CLEARCOAT_ROUGHNESS = 0.31;
}
