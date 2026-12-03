shader_type canvas_item;
render_mode unshaded, blend_disabled;

#define RELAY_ACTION_SENSOR
#include "res://player/bodycam_lens.gdshaderinc"

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D raw_scene : repeat_disable, filter_linear;
uniform bool use_raw_scene = false;
uniform vec2 action_smear = vec2(0.);
vec3 action_sample(vec2 p) {
	if (use_raw_scene) { return textureLod(raw_scene,clamp(p,vec2(0.),vec2(1.)),0.).rgb; }
	return textureLod(scene,clamp(p,vec2(0.),vec2(1.)),0.).rgb;
}
vec2 action_texel(vec2 screen_texel) {
	return use_raw_scene ? 1./vec2(textureSize(raw_scene,0)) : screen_texel;
}
#define SENSOR_TEXTURE scene

#define SENSOR_UV SCREEN_UV
#define SENSOR_PIXEL_SIZE SCREEN_PIXEL_SIZE
#include "res://player/bodycam_display.gdshaderinc"
