shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D chipped_paint : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 enamel : source_color = vec3(.24,.34,.38);
uniform float patch_size = 1.36;
varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 weights = pow(abs(normalize(world_normal)),vec3(5.0));
	weights /= max(dot(weights,vec3(1.0)),.001);
	vec3 p = world_pos / patch_size;
	vec3 sample_x = texture(chipped_paint,p.zy).rgb;
	vec3 sample_y = texture(chipped_paint,p.xz).rgb;
	vec3 sample_z = texture(chipped_paint,p.xy).rgb;
	vec3 photo = sample_x*weights.x + sample_y*weights.y + sample_z*weights.z;
	float grain = texture(relief_map,p.xy*1.7+p.zy*.21).r;
	float luminance = dot(photo,vec3(.30,.58,.12));
	float corrosion = smoothstep(-.012,.067,photo.r-photo.g + .023*(grain-.5));
	vec3 oxide = vec3(.115,.047,.021)*(.38+2.3*luminance);
	ALBEDO = mix(enamel*(.39+2.4*luminance)*(.89+.22*grain),oxide,corrosion*.95);
	ROUGHNESS = mix(.36+.24*grain,.91,corrosion);
	METALLIC = mix(.23,.05,corrosion);
	float height = .0045*luminance+.0014*grain;
	vec3 dp_x = dFdx(VERTEX), dp_y = dFdy(VERTEX);
	vec3 r1 = cross(dp_y,NORMAL), r2 = cross(NORMAL,dp_x);
	float det = dot(dp_x,r1);
	NORMAL = normalize(abs(det)*NORMAL-sign(det)*(dFdx(height)*r1+dFdy(height)*r2));
}
