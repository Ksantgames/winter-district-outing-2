shader_type spatial;
render_mode diffuse_burley;

uniform vec2 district_center;
uniform vec2 district_east;
varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	// The playable highway and its wooded slope occupy the western approach.
	if (dot(world_xz-district_center, district_east) < -345.0) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.98;
	SPECULAR = 0.12;
}
