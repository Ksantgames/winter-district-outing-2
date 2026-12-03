// Display-space optics shared by the district viewport and the relay screen copy.
uniform float lens_strength : hint_range(0.0, 1.0) = 1.0;
uniform float aberration_strength : hint_range(0.0, 1.0) = 1.0;
uniform float sensor_noise : hint_range(0.0, 1.0) = 1.0;

const vec3 BODYCAM_LUMA = vec3(0.2126, 0.7152, 0.0722);

#ifdef RELAY_ACTION_SENSOR
uniform vec2 stereo_squared = vec2(.314,.099);
uniform float raw_xy_scale = 1.;
#endif

vec2 bodycam_uv(vec2 uv, vec2 texel) {
	vec2 p = uv * 2.0 - 1.0;
#ifdef RELAY_ACTION_SENSOR
	// Inverse stereographic lens, normalized to the rectilinear field at
	// (±1,0). Changing distortion keeps the real horizontal angle constant.
	float magnification = (1.-stereo_squared.x)/(1.-dot(p*p,stereo_squared));
	return .5+.5*p*raw_xy_scale*mix(1.,magnification,lens_strength);
#else
	float inverse_aspect = texel.x / texel.y;
	vec2 sensor = p * vec2(1.0, inverse_aspect);
	float r2 = dot(sensor, sensor) / (1.0 + inverse_aspect * inverse_aspect);
	// Inverse mapping with enough overscan to sample inside the rendered image.
	float magnification = 1.0 - 0.115 * lens_strength * (1.0 - r2);
	return 0.5 + 0.5 * p * magnification;
#endif
}

vec2 bodycam_separation(vec2 uv, vec2 texel) {
#ifdef RELAY_ACTION_SENSOR
	vec2 sensor = (uv*2.-1.)*vec2(1.,texel.x/texel.y);
	float r = length(sensor);
	float split = 1.30*smoothstep(.44,1.12,r);
	return sensor/max(.0001,r)*(texel/(1280.*texel.x))*split*aberration_strength;
#else
	vec2 p = uv * 2.0 - 1.0;
	float inverse_aspect = texel.x / texel.y;
	vec2 sensor = p * vec2(1.0, inverse_aspect);
	float diagonal = length(vec2(1.0, inverse_aspect));
	float radius = length(sensor) / diagonal;
	vec2 radial = sensor / max(length(sensor), 0.001);
	vec2 uv_per_reference_pixel = texel / (1280.0 * texel.x);
	float edge_prism=.46*pow(radius,3.2)+1.08*smoothstep(.70,.98,radius);
	return radial*uv_per_reference_pixel*(edge_prism*aberration_strength);
#endif
}

// Keep native texel centres exact while interpolating the optical warp between them.
vec2 bodycam_texel(vec2 uv, vec2 texel) {
	vec2 p = uv / texel - .5;
	vec2 f = fract(p);
	return (floor(p) + mix(f, f*f*(3.0-2.0*f), .54) + .5) * texel;
}

vec3 bodycam_transmission(vec2 uv) {
	vec2 p = uv * 2.0 - 1.0;
	// The horizontal and vertical crop remains consistent when the window changes shape.
	float aperture = length(p * vec2(0.91, 0.65));
	vec3 cutoff = mix(vec3(1.041), vec3(1.045, 1.041, 1.038), aberration_strength);
	vec3 transmission = 1.0 - smoothstep(cutoff - 0.065, cutoff + 0.009, vec3(aperture));
	float falloff = 1.0 - 0.20 * smoothstep(0.45, 1.04, aperture);
	return mix(vec3(1.0), transmission * falloff, lens_strength);
}

float bodycam_grain(vec2 pixel, float luma, float time) {
	vec2 cell = floor(pixel) + vec2(25.17, 41.43) * mod(floor(time * 30.0), 127.0);
	float noise = fract(52.9829189 * fract(dot(cell, vec2(0.06711056, 0.00583715)))) - 0.5;
	float dark_detail = smoothstep(0.008, 0.085, luma) * (1.0 - smoothstep(0.12, 0.60, luma));
	return noise * (0.008 * dark_detail + 0.0015 * smoothstep(0.0, 0.18, luma));
}
