shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

instance uniform float beam_power = 1.;
instance uniform vec3 beam_origin;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float core = pow(facing, 3.);
	float extinction = exp(-.006 * distance(beam_origin, world_position));
	ALBEDO = vec3(1.0, .036, .015);
	ALPHA = beam_power * extinction * (.024 + .092 * core);
}
