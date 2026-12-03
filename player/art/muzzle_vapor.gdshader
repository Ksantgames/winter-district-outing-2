shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

instance uniform float age = 0.;
instance uniform float variant = 0.;
instance uniform float concentration = .28;

float grain(vec2 p) {
	return fract(sin(dot(p,vec2(79.4,157.2)))*31218.841);
}

float folds(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(grain(cell),grain(cell+vec2(1.,0.)),f.x),
		mix(grain(cell+vec2(0.,1.)),grain(cell+vec2(1.,1.)),f.x),f.y);
}

void vertex() {
	vec3 flow = (VIEW_MATRIX*vec4(-MODEL_MATRIX[2].xyz,0.)).xyz;
	vec2 side = normalize(vec2(-flow.y,flow.x)+vec2(.00003,.00008));
	vec3 point = NODE_POSITION_VIEW + flow*VERTEX.y;
	point.xy += side*VERTEX.x*length(MODEL_MATRIX[0].xyz);
	POSITION = PROJECTION_MATRIX*vec4(point,1.);
}

void fragment() {
	vec2 p = UV*2.-1.;
	vec2 flow = p*vec2(1.9,3.8) + vec2(variant,variant*.65+age*2.7);
	float pockets = .68*folds(flow) + .32*folds(flow*2.37+3.1);
	float curl = (folds(vec2(variant+p.y*2.45,age*1.35))-.50)*.69;
	float width = mix(.40,.81,smoothstep(-1.,1.,-p.y));
	float cross_section = (p.x+curl)/width;
	float taper = exp(-2.8*cross_section*cross_section)*(1.-smoothstep(.59,1.,abs(p.y)))
		*(1.-smoothstep(.79,1.,abs(p.x)));
	float breaks = smoothstep(.24+age*.17,.73,pockets);
	float pulse = smoothstep(0.,.065,age)*exp(-2.65*age)*(1.-smoothstep(.62,1.,age));
	ALBEDO = mix(vec3(.23,.226,.219),vec3(.29,.30,.313),pockets);
	ALPHA = taper*breaks*pulse*concentration;
}
