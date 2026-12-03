shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D rooms : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool stairwell = false;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}

float hash_cell(vec3 p) {
	p = fract(p*.1031);
	p += dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

void fragment() {
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	float det = dx.x*dy.y-dx.y*dy.x;
	float safe = sign(det+.00000000001)*max(abs(det),.00000000001);
	vec3 u_axis = (dFdx(world)*dy.y-dFdy(world)*dx.y)/safe;
	vec3 v_axis = (dFdy(world)*dx.x-dFdx(world)*dy.x)/safe;
	vec3 centre = world-u_axis*(UV.x-.5)-v_axis*(UV.y-.5);
	vec3 cell = floor(centre*1.15+.19);
	float seed = hash_cell(cell);
	float lit = step(.67,seed);
	vec3 eye = normalize(world-CAMERA_POSITION_WORLD);
	vec3 tangent = normalize(u_axis+vec3(.000001,0.,0.));
	vec3 up = -normalize(v_axis+vec3(0.,.000001,0.));
	vec3 pane_normal = normalize(cross(tangent,up));
	float incidence = max(abs(dot(eye,pane_normal)),.012);
	vec3 ray = vec3(dot(eye,tangent),dot(eye,up),incidence);
	vec3 front = vec3((UV.x-.5)*1.62, .83+(1.-UV.y)*1.43,0.);
	vec2 walls = vec2(ray.x>=0.?1.72:-1.72,ray.y>=0.?2.74:0.);
	vec2 slope = max(abs(ray.xy),vec2(.0001))*sign(ray.xy+vec2(.000001));
	vec2 side = (walls-front.xy)/slope;
	float distance_to_wall = min(min(side.x,side.y),3.35/ray.z);
	vec3 sight = normalize(front+ray*max(distance_to_wall,0.)-vec3(0.,1.54,.07));
	vec2 uv = vec2(.5+atan(sight.x,sight.z)/TAU,.5-asin(clamp(sight.y,-1.,1.))/PI);
	float room = floor(hash_cell(cell.zyx+17.1)*4.);
	vec2 tile = vec2(mod(room,2.),floor(room*.5));
	vec2 sample_at = (clamp(uv,vec2(.012),vec2(.988))+tile)*.5;
	vec2 footprint = clamp(fwidth(uv)*.5,vec2(.00012),vec2(.03));
	if (stairwell) {
		sample_at=clamp(uv,vec2(.009),vec2(.991));
		footprint*=2.;
	}
	vec3 inside = textureGrad(rooms,sample_at,vec2(footprint.x,0.),vec2(0.,footprint.y)).rgb;
	float dirt = texture(grain,world.xz*.87+world.y*.31).g;
	float frost = smoothstep(.74,.97,UV.y+dirt*.11);
	float border = smoothstep(.006,.057,min(min(UV.x,1.-UV.x),min(UV.y,1.-UV.y)));
	float curtain = smoothstep(.48,.65,abs(front.x+ray.x*.18/incidence));
	if (!stairwell) {
		inside = mix(inside,vec3(.17,.115,.071)*(dirt*.5+.58),curtain*.69);
	}
	vec3 tint = mix(vec3(1.,.51,.25),vec3(.69,.83,1.),smoothstep(.89,.99,seed));
	if (stairwell) {
		tint=vec3(.65,.73,.60);
		lit=.68;
	}
	float view_graze = 1.-incidence;
	ALBEDO = mix(vec3(.027,.043,.058)+inside*.11,vec3(.36,.44,.49),frost*.39);
	ROUGHNESS = .31+.30*frost;
	SPECULAR = .21+view_graze*.16;
	EMISSION = inside * mix(vec3(.10,.14,.21),tint*(1.15+.65*seed),lit)
		* border * (1.-frost*.59) * (1.-view_graze*.28);
}
