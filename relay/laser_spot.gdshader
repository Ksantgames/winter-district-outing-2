shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

instance uniform float return_strength = .19;

void fragment() {
	// UVs are the circular beam cross section before it meets the surface.
	// Ray-projected vertices already produce the ellipse at oblique angles.
	vec2 disk = (UV - vec2(.5)) * 2.;
	float radius = length(disk);
	float core = 1. - smoothstep(.11,.39,radius);
	float halo = 1. - smoothstep(.14, 1., radius);
	ALBEDO = vec3(1.0,.030,.009) * (.64 + 1.44 * core) + core * vec3(.12,.25,.16);
	ALPHA = return_strength * COLOR.a * (core + halo*.22);
}
