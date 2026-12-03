shader_type spatial;
render_mode diffuse_burley, cull_disabled;
uniform sampler2D pattern : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
void fragment() {
	vec2 frame = UV*2.-1.;
	float line = 1.-smoothstep(.16,.54,fwidth(UV.y)*181.);
	float scan = 1.-.10*line*(.5+.5*cos(UV.y*1137.));
	float corners = 1.-.42*pow(length(frame)*.70,2.);
	vec3 image = texture(pattern,UV).rgb*vec3(.88,1.05,.94);
	ALBEDO = image*.14;
	ROUGHNESS = .18;
	SPECULAR = .66;
	EMISSION = image*scan*corners*(.88+.028*sin(TIME*19.));
}
