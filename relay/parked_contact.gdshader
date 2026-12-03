shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D footprint : source_color, filter_linear_mipmap,repeat_disable;
void fragment() {
	vec4 contact=texture(footprint,UV);
	ALBEDO=contact.rgb;
	ALPHA=contact.a;
}
