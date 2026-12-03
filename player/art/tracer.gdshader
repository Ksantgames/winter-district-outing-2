shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

instance uniform float visibility = 1.0;
varying float tail;

void vertex() {
	vec3 rear_axis = (VIEW_MATRIX*vec4(MODEL_MATRIX[2].xyz,0.)).xyz;
	vec3 side = vec3(normalize(vec2(-rear_axis.y,rear_axis.x)+vec2(.00003,.00001)),0.);
	vec3 center = NODE_POSITION_VIEW + rear_axis * VERTEX.y;
	center += side * VERTEX.x * length(MODEL_MATRIX[0].xyz);
	POSITION = PROJECTION_MATRIX * vec4(center,1.);
	tail = clamp(VERTEX.y + .5,0.0,1.0);
}

void fragment() {
	float cross_section = abs(UV.x*2.-1.);
	float profile = .79*exp(-12.*cross_section*cross_section) + .21*exp(-3.2*cross_section*cross_section);
	float hot_tip = 1.0-smoothstep(.035,.48,tail);
	float fade = pow(1.0-tail,1.8) * (1.-smoothstep(.82,1.,cross_section));
	ALBEDO = mix(vec3(1.,.51,.19),vec3(2.1,1.53,.91),hot_tip);
	ALPHA = profile * fade * visibility;
}
