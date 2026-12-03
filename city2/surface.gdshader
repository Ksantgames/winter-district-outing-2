shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform int surface = 0;
uniform sampler2D finish : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grit : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D surface_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sleet : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float snow_depth = .028;
uniform vec2 station_centre;
varying vec3 world;

void vertex() {
	if (surface == 1) {
		VERTEX.y += snow_depth;
	}
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

void fragment() {
	float drift = texture(grit, world.xz * .042).g;
	float grain = texture(grit, world.xz * 1.84).r;
	float coarse = texture(grit, world.xz * .21).b;
	vec3 photo = texture(finish, world.xz * .52).rgb;
	if (surface == 1) {
		float grade = 1.-abs((mat3(INV_VIEW_MATRIX)*NORMAL).y);
		float melt = smoothstep(.075,.36,grade)*(.13+.31*coarse);
		float cover = COLOR.r + (drift-.52)*.27 + (grain-.5)*.11 - melt;
		if (cover < .36) { discard; }
		float edge = smoothstep(.34,.72,cover);
		vec3 powder = mix(vec3(.29,.335,.396),vec3(.69,.75,.80),edge);
		float windcrust=texture(grit,world.xz*vec2(.73,.26)+vec2(drift*.31,coarse*.12)).b;
		ALBEDO = powder*(.74+.39*photo.r)*(.76+.30*coarse+.11*grain)*mix(1.,.79,melt);
		ALBEDO *= mix(.91,1.10,smoothstep(.22,.82,windcrust));
		vec2 packed=texture(surface_normal,world.xz*.78).rg*2.-1.;
		NORMAL=normalize(NORMAL + mat3(VIEW_MATRIX)*vec3(packed.x,0.,packed.y)*(.11+.13*windcrust));
		ROUGHNESS = mix(.62,.95,edge);
		SPECULAR = .22;
	} else if (surface == 2 || surface == 5) {
		float damp = smoothstep(.36,.69,.50*drift+.50*coarse);
		ALBEDO = photo*(.68+.46*grain)*(1.-damp*.38);
		float salt = smoothstep(.49,.81,drift*.64+coarse*.36);
		ALBEDO = mix(ALBEDO,vec3(.17,.198,.221)*(grain*.56+.58),salt*.53);
		ROUGHNESS = mix(.88,.47,damp);
		SPECULAR = .27;
		// Thaw and overnight frost leave independent patches on the same road.
		vec2 storm=world.xz*mat2(vec2(.927,.375),vec2(-.375,.927));
		float pools=texture(grit,storm*vec2(.102,.062)).b;
		float rims=texture(grit,storm*.56+vec2(coarse*.32,drift*.31)).g;
		float ice=smoothstep(.54,.71,pools*.53+coarse*.31+rims*.16);
		float hard_crust=smoothstep(.43,.64,pools*.44+rims*.43+grain*.13)*(1.-ice*.65);
		vec3 frozen=texture(sleet,world.xz*.44).rgb;
		ALBEDO=mix(ALBEDO,frozen*vec3(.66,.77,.91),hard_crust*.57);
		ALBEDO=mix(ALBEDO,ALBEDO*vec3(.59,.68,.78)+vec3(.009,.014,.023),ice*.78);
		ROUGHNESS=mix(ROUGHNESS,.29+rims*.22,ice*.85);
		SPECULAR=mix(SPECULAR,.43,ice*.72);
		vec2 asperity=texture(surface_normal,world.xz*.87).rg*2.-1.;
		NORMAL=normalize(NORMAL + mat3(VIEW_MATRIX)*vec3(asperity.x,0.,asperity.y)*mix(.39,.12,max(damp,ice)));
		float station=1.-smoothstep(34.,71.,distance(world.xz,station_centre));
		if (station > .0) {
			float runoff = texture(grit, world.xz * vec2(.31,.09) + vec2(drift*.17,0.)).r;
			float water = smoothstep(.53,.73,runoff*.67+drift*.33);
			ALBEDO *= 1.-water*.19*station;
			ROUGHNESS = mix(ROUGHNESS,mix(.86,.43,water*.76+damp*.24),station);
			SPECULAR = mix(SPECULAR,mix(.22,.38,water),station);
		}
	} else if (surface == 3) {
		float rut = COLOR.g;
		vec3 track = mix(photo*.68,photo*vec3(.65,.55,.44),rut);
		float snow = (1.-rut)*smoothstep(.40,.66,coarse*.64+drift*.36);
		ALBEDO = mix(track,vec3(.43,.48,.52)*(grain*.35+.75),snow*.79);
		ROUGHNESS = .78-rut*.29;
		SPECULAR = .27;
	} else if (surface == 8) {
		float exposed=smoothstep(.34,.77,drift*.51+coarse*.28+grain*.21);
		vec3 trampled=mix(vec3(.28,.306,.33),vec3(.14,.143,.15),exposed);
		ALBEDO=mix(trampled,photo*vec3(.59,.65,.73),.37)*(.84+.28*grain);
		float outline=abs(UV.x)+(coarse-.53)*.21+(grain-.48)*.13;
		float clear=(1.-smoothstep(.68,.98,outline))*smoothstep(.025,.48,UV.y+(grain-.45)*.13);
		if(clear<.075){discard;}
		vec3 tracked_snow=vec3(.51,.57,.60)*(.77+.27*grain+.21*coarse);
		ALBEDO=mix(tracked_snow,ALBEDO,clear);
		ROUGHNESS=mix(.78,.46,exposed);
		SPECULAR=.26;
		vec2 stones=texture(surface_normal,world.xz*1.25).rg*2.-1.;
		NORMAL=normalize(NORMAL + mat3(VIEW_MATRIX)*vec3(stones.x,0.,stones.y)*.32);
	} else if (surface == 9) {
		float scars=texture(grit,world.xz*vec2(4.8,2.1)).r;
		float loss=smoothstep(.35,.76,drift*.36+coarse*.29+scars*.35);
		vec3 ochre=vec3(.48,.47,.42)*(1.-loss*.33);
		ALBEDO=mix(ochre,photo*.67,loss*.57);
		ROUGHNESS=mix(.72,.92,loss);
		SPECULAR=.23;
	} else if (surface == 10) {
		float dry=smoothstep(.11,.75,grain*.47+coarse*.53);
		float reach=smoothstep(.13,1.4,UV.y+(drift-.46)*.77);
		float charred=reach*(1.-smoothstep(.42,.91,abs(UV.x)+(coarse-.36)*.38));
		if(charred<.14+grain*.26){discard;}
		ALBEDO=mix(vec3(.115,.095,.081),vec3(.024,.022,.021),charred*(.445+.55*dry));
		ROUGHNESS=.95;
	} else {
		ALBEDO = photo*(.62+.42*drift+.12*grain);
		ROUGHNESS = .85;
	}
}
