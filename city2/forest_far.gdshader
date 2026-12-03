shader_type spatial;
render_mode diffuse_burley, specular_disabled;

void fragment() {
	float snow = smoothstep(.10,.52, max(COLOR.r, max(COLOR.g, COLOR.b)));
	vec3 needles = max(COLOR.rgb*.62,vec3(.023,.037,.040));
	vec3 dust = mix(vec3(.08,.113,.132),vec3(.31,.38,.43),snow);
	ALBEDO = mix(needles,dust,snow*.70);
	ROUGHNESS = .94;
}
