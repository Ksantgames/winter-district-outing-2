shader_type spatial;
render_mode unshaded;

uniform sampler2D rear_view : source_color, repeat_disable, filter_linear;
varying float pane;

void vertex() {
	// All three silvered faces share a surface in the articulated original.
	pane = abs(VERTEX.x) < .24 ? 0. : sign(VERTEX.x);
}

void fragment() {
	float exterior = abs(pane);
	float half_span = mix(.36, .20, exterior);
	vec2 sample_uv = vec2(.5 + pane * .25 + (.5 - UV.x) * half_span * 2.,
			.51 + (UV.y - .5) * mix(.65, .93, exterior));
	vec3 reflected = texture(rear_view, sample_uv).rgb;
	ALBEDO = reflected * vec3(.70, .76, .77);
}
