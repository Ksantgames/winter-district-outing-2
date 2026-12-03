uniform float brightness : hint_range(0.55, 1.55) = 1.0;
uniform float contrast : hint_range(0.6, 1.5) = 1.0;
uniform float exposure : hint_range(-2.0, 2.0) = 0.0;
uniform float sharpness : hint_range(0.0, 1.0) = 0.0;
uniform float stylization : hint_range(0.0, 1.0) = 0.0;
uniform float grain : hint_range(0.0, 1.0) = 0.0;
uniform float meter_ev = 0.0;
uniform float meter_glare = 0.0;
uniform float meter_iso = 1.0;
uniform vec3 meter_white = vec3(1.0);

#ifdef RELAY_ACTION_SENSOR
// Small, correlated colour errors in dark patches from a Bayer sensor. Luminance
// noise below remains per photosite.
float sensor_hash(vec2 xy, float tick) {
	return fract(52.9829189*fract(dot(xy+tick*vec2(17.91,31.72),vec2(.06711056,.00583715))))-.5;
}
vec2 color_grain(vec2 pixel, float tick) {
	vec2 xy = pixel/3.3;
	vec2 cell = floor(xy);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(xy));
	vec2 a = vec2(sensor_hash(cell,tick),sensor_hash(cell+37.,tick));
	vec2 b = vec2(sensor_hash(cell+vec2(1.,0.),tick),sensor_hash(cell+vec2(38.,37.),tick));
	vec2 c = vec2(sensor_hash(cell+vec2(0.,1.),tick),sensor_hash(cell+vec2(37.,38.),tick));
	vec2 d = vec2(sensor_hash(cell+1.,tick),sensor_hash(cell+38.,tick));
	return mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
}
#endif

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

float bayer_pair(vec2 bit) {
	return 2.0 * bit.x + 3.0 * bit.y - 4.0 * bit.x * bit.y;
}

vec3 retro_palette(vec3 color, vec2 pixel) {
	float dither = 4.0 * bayer_pair(mod(pixel, 2.0))
		+ bayer_pair(mod(floor(pixel * 0.5), 2.0));
	dither = (dither + 0.5) / 16.0 - 0.5;
	float levels = mix(42.0, 13.0, stylization);
	float luma = dot(color, LUMA);
	vec3 graded = mix(color, vec3(luma), 0.23);
	graded *= mix(vec3(0.93, 0.99, 1.055), vec3(1.06, 1.015, 0.95), luma);
	return floor(graded * levels + 0.5 + dither) / levels;
}

void fragment() {
	vec2 sensor_uv = SENSOR_UV;
	vec2 pixel_size = SENSOR_PIXEL_SIZE;
#include "res://player/bodycam_sample.gdshaderinc"
	if (sharpness > 0.001) {
#ifdef RELAY_ACTION_SENSOR
		vec2 x_step = vec2(raw_size.x,0.);
		vec2 y_step = vec2(0.,raw_size.y);
		vec3 neighbours = action_sample(sample_uv-x_step)+action_sample(sample_uv+x_step)
			+action_sample(sample_uv-y_step)+action_sample(sample_uv+y_step);
		vec3 edge=clamp(action_sample(sample_uv)-neighbours*.25,vec3(-.18),vec3(.18));
#else
		vec2 x_step = vec2(SENSOR_PIXEL_SIZE.x, 0.0);
		vec2 y_step = vec2(0.0, SENSOR_PIXEL_SIZE.y);
		vec3 neighbours = texture(SENSOR_TEXTURE, sample_uv - x_step).rgb
			+ texture(SENSOR_TEXTURE, sample_uv + x_step).rgb
			+ texture(SENSOR_TEXTURE, sample_uv - y_step).rgb
			+ texture(SENSOR_TEXTURE, sample_uv + y_step).rgb;
		vec3 edge = clamp(texture(SENSOR_TEXTURE, sample_uv).rgb - neighbours * 0.25, vec3(-0.18), vec3(0.18));
#endif
		color += edge * sharpness;
	}

	float highlight = smoothstep(.70, .98, max(color.r, max(color.g, color.b)));
	color = max(vec3(0.0), color * meter_white * exp2((exposure + meter_ev) / 2.2));
#ifdef RELAY_ACTION_SENSOR
	// Field-dependent scatter around actual bright texels; leave every underlying
	// texel intact. Nothing from this pass is superimposed on the HUD CanvasLayer.
	vec2 spread = pixel_size*(2.+.9*max(meter_glare,0.));
	vec3 a = action_sample(sample_uv+vec2(spread.x,0.));
	vec3 b = action_sample(sample_uv-vec2(spread.x,0.));
	vec3 c = action_sample(sample_uv+vec2(0.,spread.y));
	vec3 d = action_sample(sample_uv-vec2(0.,spread.y));
	vec3 surround = max(a-.75,vec3(0.))+max(b-.75,vec3(0.))+max(c-.75,vec3(0.))+max(d-.75,vec3(0.));
	color += surround*(.037+.047*meter_glare)*vec3(1.,.92,.84);
	float brightness_before = dot(color,LUMA);
	float shadows = smoothstep(.013,.115,brightness_before)*(1.-smoothstep(.20,.56,brightness_before));
	float iso_lift = clamp((meter_iso-.92)*.55,0.,1.);
	color += vec3(.014,.017,.024)*shadows*(.36+.64*iso_lift);
	float shoulder = smoothstep(.57,.91,brightness_before);
	color *= mix(vec3(1.),vec3(1.019,1.,.976),shoulder);
#endif
	color += vec3(.105) * highlight * meter_glare;
	color = pow(color, vec3(1.0 / brightness));
	color = max((color - 0.5) * contrast + 0.5, vec3(0.0));
	vec2 pixel = floor(sensor_uv / pixel_size);
	color += sensor_noise * bodycam_grain(pixel, dot(color, LUMA), TIME) * sqrt(meter_iso);
#ifdef RELAY_ACTION_SENSOR
	float dark = smoothstep(.012,.10,dot(color,LUMA))*(1.-smoothstep(.23,.64,dot(color,LUMA)));
	float tick = mod(floor(TIME*24.),127.);
	vec2 chroma = color_grain(pixel,tick);
	vec3 noise = vec3(chroma.x,-.21*chroma.x-.09*chroma.y,chroma.y)*.009;
	noise += vec3(sensor_hash(pixel,tick)*.018);
	color += sensor_noise*noise*dark*sqrt(meter_iso);
#endif
	if (stylization > 0.001) {
		color = mix(color, retro_palette(color, pixel), stylization);
	}
	if (grain > 0.001) {
		vec2 cell = pixel + vec2(25.17, 41.43) * mod(floor(TIME * 24.0), 127.0);
		float noise = fract(52.9829189 * fract(dot(cell, vec2(0.06711056, 0.00583715)))) - 0.5;
		float luma_weight = 1.0 - 0.65 * abs(dot(color, LUMA) * 2.0 - 1.0);
		color += grain * 0.14 * luma_weight * noise;
	}
	COLOR = vec4(clamp(color, vec3(0.0), vec3(1.0)), 1.0);
}
