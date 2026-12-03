// Sample here in the calling fragment, so Godot binds the CanvasItem's own TEXTURE correctly.
vec2 warped = bodycam_uv(sensor_uv, pixel_size);
vec2 separation = bodycam_separation(sensor_uv, pixel_size);
#ifdef RELAY_ACTION_SENSOR
vec2 raw_size = action_texel(pixel_size);
vec2 sample_uv = bodycam_texel(warped,raw_size);
vec3 color = action_sample(sample_uv);
// Green and the central field retain the original luminance detail. The
// wavelength shift and a small chroma-only spread grow towards the periphery.
if (dot(separation,separation) > 0.) {
	vec3 inner = action_sample(bodycam_texel(bodycam_uv(sensor_uv-separation,pixel_size),raw_size));
	vec3 outer = action_sample(bodycam_texel(bodycam_uv(sensor_uv+.87*separation,pixel_size),raw_size));
	color = vec3(inner.r,color.g,outer.b);
	vec3 softened = (inner+outer)*.5;
	vec3 chroma_delta = softened-color;
	color += .22*(chroma_delta-vec3(dot(chroma_delta,BODYCAM_LUMA)));
}
// Transient peripheral smear. The central field and HUD remain at their
// original resolution even during a sprint or the first frames of recoil.
vec2 field = (sensor_uv-.5)*vec2(2.,1.45);
float edge_weight = smoothstep(.57,1.10,length(field));
float smear_mix = edge_weight*(.46*action_smear.x+.66*action_smear.y);
if (smear_mix > .007) {
	vec2 heading = normalize(field);
	vec2 stride = heading*pixel_size*(2.85*action_smear.x+4.8*action_smear.y)*edge_weight;
	vec3 near_tap = action_sample(bodycam_uv(sensor_uv-stride*.66,pixel_size));
	vec3 far_tap = action_sample(bodycam_uv(sensor_uv+stride,pixel_size));
	color = mix(color,near_tap*.48+far_tap*.52,clamp(smear_mix,0.,.77));
}
#else
vec2 sample_uv = bodycam_texel(warped,pixel_size);
vec3 color = textureLod(SENSOR_TEXTURE, sample_uv, 0.0).rgb;
color.r = textureLod(SENSOR_TEXTURE, bodycam_texel(warped + separation, pixel_size), 0.0).r;
color.b = textureLod(SENSOR_TEXTURE, bodycam_texel(warped - separation, pixel_size), 0.0).b;
color *= bodycam_transmission(sensor_uv);
#endif
