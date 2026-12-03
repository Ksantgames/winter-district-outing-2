shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D chipped_paint : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D salt : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 panel;
varying vec3 face;

void vertex() {
	// The body shell is centred and normalised in the source city-bus GLB.
	panel = VERTEX * 6.0 + vec3(0.,1.575,0.);
	face = NORMAL;
}

void fragment() {
	vec2 surface = abs(face.x) > .6 ? panel.zy : panel.xy;
	vec3 enamel = texture(chipped_paint, surface * vec2(.63,.91)).rgb;
	float streak = texture(salt,surface * vec2(1.7,.26)).r;
	float grains = texture(salt,surface * .64 + vec2(.15,.43)).g;
	float spray = 1.0 - smoothstep(.40,.98,panel.y + (streak-.50)*.54);
	float stripe = smoothstep(.74,.76,panel.y) * (1.-smoothstep(.88,.90,panel.y));
	vec3 livery = mix(vec3(.086,.192,.166),vec3(.54,.51,.34),stripe);
	float chips = smoothstep(.065,.19,enamel.r-enamel.g) * .79;
	ALBEDO = mix(livery * (.81+.42*grains), vec3(.157,.080,.045),chips);
	ALBEDO = mix(ALBEDO, vec3(.285,.261,.219), spray*(.30+.58*grains));
	ROUGHNESS = clamp(.34+.23*streak+.26*spray+.19*chips,0.,1.);
	METALLIC = .22*(1.-spray);
}
