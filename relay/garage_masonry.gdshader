shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D bricks : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D limewash : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D pores : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 world_p;
varying vec3 face;
varying float floor_height;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
	// The garage and its adjoining cooperative bays stand on the 4.6 m yard.
	// World height keeps the damp plinth continuous across instanced wall panels.
	floor_height = world_p.y - 4.65;
}

void fragment() {
	float across = abs(face.x) > .6 ? world_p.z : world_p.x;
	vec2 wall = vec2(across,world_p.y);
	vec3 brick = texture(bricks,wall*vec2(.36,.43)).rgb;
	vec3 plaster = texture(limewash,wall*.45).rgb;
	float broad = texture(pores,wall*vec2(.16,.27)).r;
	float cracks = texture(pores,wall*vec2(1.37,.81)).r;
	float islands = broad*.8 + cracks*.2 + .10*sin(across*2.7+.3);
	float boundary = 1.71 + .42*sin(across*1.72) + (islands-.5)*2.1;
	float wash = smoothstep(-.075,.075,floor_height-boundary) * smoothstep(.33,.51,islands);
	float moisture = (1.0-smoothstep(.22,.96+(broad-.5)*.8,floor_height));
	float chalk = dot(plaster,vec3(.30,.59,.11));
	ALBEDO = mix(brick*vec3(.68,.69,.65),vec3(.35,.34,.29)*(.48+1.6*chalk),wash);
	ALBEDO *= (1.0-.52*moisture)*(.83+.29*broad);
	ROUGHNESS = .91-.21*moisture;
	float height = .009*dot(brick,vec3(.28,.6,.12))*(1.0-wash)+.0009*cracks;
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 rx = cross(dy,NORMAL), ry = cross(NORMAL,dx);
	float det = dot(dx,rx);
	NORMAL = normalize(abs(det)*NORMAL-sign(det)*(dFdx(height)*rx+dFdy(height)*ry));
}
