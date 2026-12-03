shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * length(MODEL_MATRIX[0].xyz),0.),
		vec4(INV_VIEW_MATRIX[1].xyz * length(MODEL_MATRIX[1].xyz),0.),
		vec4(INV_VIEW_MATRIX[2].xyz,0.), MODEL_MATRIX[3]);
}

void fragment() {
	float radius = length((UV - vec2(.5))*2.);
	float core = 1. - smoothstep(.08,.38,radius);
	float halo = pow(max(1.-radius,0.),2.0);
	ALBEDO = mix(vec3(1.48,.68,.21),vec3(2.65,2.05,1.27),core);
	ALPHA = core*.88 + halo*.40;
}
