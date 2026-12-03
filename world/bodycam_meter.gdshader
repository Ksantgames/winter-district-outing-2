shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D camera_image : filter_linear, repeat_disable;

void fragment() {
	// Centre-weighted sparse grid with a denser spot around the optical axis.
	vec2 p = UV * 2.0 - 1.0;
	vec2 at = .5 + p * (.11 + .30 * abs(p));
	vec2 tap = (.11 + .60 * abs(p)) / vec2(48.0, 30.0) * .46;
	vec3 a = textureLod(camera_image, at + tap, 0.0).rgb;
	vec3 b = textureLod(camera_image, at - tap, 0.0).rgb;
	vec3 c = textureLod(camera_image, at + vec2(tap.x, -tap.y), 0.0).rgb;
	vec3 d = textureLod(camera_image, at + vec2(-tap.x, tap.y), 0.0).rgb;
	COLOR = vec4((a + b + c + d)*.25, 1.0);
}
