shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D grit : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 base_tint : source_color = vec4(.18,.34,.39,1.0);
uniform float base_roughness = .42;
uniform bool glass = false;
uniform bool moving_body = false;
varying vec3 paint_point;
varying vec3 paint_normal;
varying float paint_height;

void vertex() {
	paint_point = moving_body ? VERTEX : (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	paint_normal = moving_body ? NORMAL : normalize(MODEL_NORMAL_MATRIX * NORMAL);
	paint_height = VERTEX.y;
}

void fragment() {
	vec3 facing = abs(normalize(paint_normal));
	vec2 surface = facing.y > .58 ? paint_point.xz : vec2(paint_point.x+paint_point.z*.93,paint_point.y);
	vec4 wear = texture(grit,surface*vec2(2.4,3.6));
	float flecks = texture(grit,surface*12.0+vec2(.18,.67)).r;
	float streaks = texture(grit,surface*vec2(9.0,.91)+vec2(.71,.33)).g;
	float dirt = smoothstep(.31,.70,wear.r*.43+streaks*.39+flecks*.18);
	float edge = 1.0 - smoothstep(.34,.86,paint_height);
	float dust = smoothstep(.45,.78,dirt*.78+flecks*.22)*edge;
	vec3 paint = base_tint.rgb * (.84+.20*wear.g+.13*flecks);
	vec3 residue = mix(vec3(.21,.25,.29),vec3(.36,.40,.44),flecks);
	if (moving_body) {
		float splash = 1.-smoothstep(.31,.63 + .29*streaks + .18*wear.r,paint_height);
		dust = clamp(dust + splash*(.31+.52*wear.g),0.,1.);
		residue = mix(vec3(.061,.048,.036),vec3(.37,.32,.25), flecks*.63+wear.g*.26);
	}
	if (glass) {
		float seal = (1.0-smoothstep(.975,1.15,paint_height))*.63;
		float frost = smoothstep(.43,.73,wear.g*.64+flecks*.36)*seal;
		ALBEDO = mix(paint*.72,residue,frost);
		ROUGHNESS = mix(.18+wear.r*.19,.87,frost);
		SPECULAR = mix(.55,.15,frost);
	} else {
		ALBEDO = mix(paint,residue,dust*.67);
		METALLIC = .12*(1.0-dust);
		ROUGHNESS = clamp(base_roughness + dirt*.21 + dust*.27, .28,.93);
		SPECULAR = mix(.46,.14,dust);
		CLEARCOAT = .34*(1.0-dirt*.80)*(1.0-dust);
		CLEARCOAT_ROUGHNESS = .25+streaks*.19;
	}
}
