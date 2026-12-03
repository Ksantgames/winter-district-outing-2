shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;

varying float facing;

void vertex() {
	vec3 to_eye = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	float distance_to_eye = length(to_eye);
	vec3 beam_forward = -normalize(MODEL_MATRIX[2].xyz);
	facing = smoothstep(0.18,0.94,dot(beam_forward,to_eye/max(distance_to_eye,0.01)));
	facing *= 1.0 - smoothstep(20.0,49.0,distance_to_eye);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],
		INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	float radius = length(p);
	float edge = 1.0-smoothstep(0.56,1.0,radius);
	float core = exp(-radius*18.0);
	float corona = exp(-radius*5.5);
	float ray = exp(-abs(p.x)*34.0-abs(p.y)*4.1);
	float ray_cross = exp(-abs(p.y)*38.0-abs(p.x)*4.8);
	float luminance = (0.80*core+0.31*corona+0.14*ray+0.12*ray_cross)*edge*facing;
	if (luminance < 0.002) {
		discard;
	}
	ALBEDO = vec3(1.0,0.86,0.70)*luminance;
	ALPHA = 1.0;
}
