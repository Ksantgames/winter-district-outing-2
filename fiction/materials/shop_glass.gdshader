shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D patina : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 surface = vec2(world.x + world.z, world.y);
	float dust = texture(patina, surface * vec2(.83,.23)).g;
	float rivulets = texture(patina, surface * vec2(2.4,.15)).r;
	float deposit = smoothstep(.48,.83,dust*.56+rivulets*.44);
	float grazing = pow(1.0-clamp(abs(dot(normalize(NORMAL),normalize(VIEW))),0.0,1.0), 4.0);
	ALBEDO = mix(vec3(.066,.099,.108),vec3(.26,.26,.23),deposit);
	ROUGHNESS = mix(.085,.42,deposit);
	SPECULAR = .54;
	ALPHA = .105 + grazing*.35 + deposit*.20;
}
