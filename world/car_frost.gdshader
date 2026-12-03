shader_type spatial;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec3 paint : source_color = vec3(0.52, 0.57, 0.60);
uniform vec3 snow : source_color = vec3(0.78, 0.84, 0.88);
varying vec2 roof;

void vertex() {
	roof = VERTEX.xz;
}

void fragment() {
	float flakes = texture(grain, roof * 2.1).r;
	float crystals = texture(grain, roof * 8.6 + vec2(0.31)).g;
	vec2 edge = abs((roof - vec2(0.0, 0.17)) / vec2(0.51, 0.36));
	float deposits = 1.0 - smoothstep(0.79, 0.98, max(edge.x, edge.y) + (flakes - 0.5) * 0.18);
	ALBEDO = mix(paint, snow * (0.81 + 0.19 * flakes + 0.10 * crystals), deposits);
	ROUGHNESS = mix(0.36, 0.94, deposits);
	METALLIC = 0.51 * (1.0 - deposits);
	SPECULAR = mix(0.52, 0.14, deposits);
}
