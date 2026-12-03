shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D crystal_texture : filter_linear_mipmap;
uniform sampler2D shelter_roofs : filter_nearest, repeat_disable;
uniform vec2 wind_velocity = vec2(2.9,-0.75);
uniform float snow_strength = 1.0;
uniform float gust_strength = 0.0;
uniform float shelter_world_to_uv = 0.0;
uniform float near_flake_scale : hint_range(0.3, 1.0) = 1.0;
uniform float snowfall_detail : hint_range(0.0, 1.0) = 0.0;
uniform bool ground_flow=false;
uniform float powder_fraction=.115;
uniform float daylight=1.;
uniform float local_power[12];
uniform float local_radius[12];
uniform bool vehicle_beams=false;
uniform vec3 beam_sources[2];
uniform vec3 beam_axis;
uniform vec3 beam_shape;
uniform vec3 beam_tint;
uniform vec3 lit_lamps[12];
uniform vec3 lamp_colors[12];
uniform int lit_lamp_count = 0;
uniform bool headlamp_active = false;
uniform vec3 headlamp_origin;
uniform vec3 headlamp_direction = vec3(0.0,0.0,-1.0);
uniform bool shelter_enabled = false;
uniform vec3 shelter_start;
uniform vec3 shelter_end;
uniform vec3 roof_minima[16];
uniform vec3 roof_maxima[16];
uniform int roof_count = 0;
varying float lamplight;
varying vec3 light_tint;
varying float flake_opacity;
varying float near_fade;
varying float powder_wisp;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 view_pos = (VIEW_MATRIX*vec4(center,1.0)).xyz;
	float size_factor = length(MODEL_MATRIX[0].xyz);
	float flutter = sin(INSTANCE_CUSTOM.x+INSTANCE_CUSTOM.w*2.2);
	vec3 fall = vec3(wind_velocity.x+flutter*0.65, -1.30+flutter*0.2, wind_velocity.y);
	fall.y -= .58*snowfall_detail;
	vec2 heading = (VIEW_MATRIX*vec4(fall,0.0)).xy;
	vec2 up = normalize(heading+vec2(0.0001));
	vec2 right = vec2(up.y,-up.x);
	float depth = max(0.0,-view_pos.z);
	float width = max(.024*size_factor, min(depth,16.0)*.00111);
	float streak = max((.032+length(heading)*.033)*size_factor,min(depth,22.0)*.00208);
	// The small crystals remain visible farther out, particularly below a lit fixture.
	width *= mix(1.0,mix(.72,.96,INSTANCE_CUSTOM.z),snowfall_detail);
	streak *= mix(1.0,mix(.75,1.24,INSTANCE_CUSTOM.x/6.283),snowfall_detail);
	float close_size = mix(near_flake_scale,1.0,smoothstep(2.0,12.0,depth));
	width *= close_size;
	streak *= close_size;
	powder_wisp = 1.0 - step(powder_fraction, INSTANCE_CUSTOM.y);
	if(ground_flow && powder_wisp>.5) {
		heading=(VIEW_MATRIX*vec4(wind_velocity.x,.08,wind_velocity.y,0.)).xy;
		up=normalize(heading+vec2(.0001));
		right=vec2(up.y,-up.x);
	}
	width *= mix(1.0,mix(3.4,2.2,snowfall_detail),powder_wisp);
	streak *= mix(1.0,mix(9.0,4.6,snowfall_detail),powder_wisp);
	// A shutter integrates a short path. Limit its screen angle even when a gust
	// carries a fast particle almost through the lens.
	float metres_per_pixel = 2.0*max(depth,.01)/(VIEWPORT_SIZE.y*PROJECTION_MATRIX[1][1]);
	float pixel_scale = VIEWPORT_SIZE.y/720.0;
	float max_streak = mix(9.0,17.0,powder_wisp) * (1.0+.18*gust_strength);
	if(ground_flow && powder_wisp>.5) { max_streak=mix(13.,52.,gust_strength); }
	streak = min(streak*snow_strength*(1.0+.30*gust_strength),max_streak*metres_per_pixel*pixel_scale);
	width = min(width*snow_strength*(1.0+.48*gust_strength),mix(2.4,6.0,powder_wisp)*metres_per_pixel*pixel_scale);
	view_pos.xy += VERTEX.x*right*width + VERTEX.y*up*streak;
	POSITION = PROJECTION_MATRIX * vec4(view_pos,1.0);
	near_fade = smoothstep(.78,2.25,depth) * (1.0-smoothstep(21.0+9.0*snowfall_detail,48.0+17.0*snowfall_detail,depth));
	near_fade *= mix(1.0,smoothstep(1.3,3.8,depth),powder_wisp);
	float sparse = 1.0-smoothstep(.44,.57,INSTANCE_CUSTOM.z);
	flake_opacity = mix(.61,1.0,sparse) + gust_strength * mix(.65,.38,sparse);
	flake_opacity *= 1.0+.55*snowfall_detail*smoothstep(3.0,11.0,depth);
	if (shelter_enabled && all(greaterThanEqual(center, shelter_start))
			&& all(lessThanEqual(center, shelter_end))) {
		near_fade = 0.0;
	}
	if (shelter_world_to_uv > 0.0) {
		float roof = textureLod(shelter_roofs,center.xz*shelter_world_to_uv+vec2(.5),0.0).r;
		if (roof > 0.0 && center.y < roof) {
			near_fade = 0.0;
		}
	}
	for (int i = 0; i < roof_count; i++) {
		if (all(greaterThanEqual(center,roof_minima[i])) && all(lessThanEqual(center,roof_maxima[i]))) {
			near_fade = 0.0;
			break;
		}
	}
	lamplight = 0.0;
	light_tint = vec3(1.0);
	for (int i = 0; i < lit_lamp_count; i++) {
		vec3 relative = center-lit_lamps[i];
		float region = (1.0-smoothstep(1.2,9.0+snowfall_detail*2.0,length(relative)))
			* (1.0-smoothstep(-.1,1.5,relative.y))
			* (1.0-smoothstep(2.2,6.2+snowfall_detail*1.4,length(relative.xz)));
		if(ground_flow) {
			float r=max(local_radius[i],.1);
			float d=length(relative);
			region=clamp(local_power[i]*(1.-smoothstep(.21*r,r,d))/(1.+.077*d*d),0.,1.);
		}
		if (region > lamplight) {
			light_tint = lamp_colors[i];
			lamplight = region;
		}
	}
	if(vehicle_beams && near_fade>.01) {
		for(int i=0;i<2;i++) {
			vec3 delta=center-beam_sources[i];
			float d=max(length(delta),.01);
			float cone=smoothstep(beam_shape.x,1.,dot(delta/d,beam_axis));
			float lit=clamp(cone*beam_shape.z*(1.-smoothstep(.59*beam_shape.y,beam_shape.y,d))/(1.+.105*d*d),0.,1.);
			if(lit>lamplight) { lamplight=lit; light_tint=beam_tint; }
		}
	}
	if (headlamp_active && near_fade > .01) {
		vec3 offset = center-headlamp_origin;
		float distance_squared = dot(offset,offset);
		float distance_to_light = sqrt(distance_squared);
		float axis = dot(offset,headlamp_direction)/max(distance_to_light,.01);
		float core = smoothstep(.946,.995,axis);
		float spill = smoothstep(.799,.972,axis);
		float reach = smoothstep(1.0,2.5,distance_to_light)
			* (1.0-smoothstep(9.0,23.0,distance_to_light));
		float lit = (.86*core+.24*spill)*reach/(1.0+.043*distance_squared);
		lit *= mix(1.0,.27,powder_wisp);
		if (lit > lamplight) {
			light_tint = mix(vec3(.73,.84,1.0),vec3(1.0,.97,.88),core);
			lamplight = lit;
		}
	}
}

void fragment() {
	float flake = texture(crystal_texture,UV).a;
	if (powder_wisp > .5) {
		vec2 shape = UV*2.0-1.0;
		shape.x += .21*sin(7.0*shape.y + TIME*.76);
		float stretched = dot(shape*vec2(1.25,.88),shape*vec2(1.25,.88));
		float tuft = (1.0-smoothstep(.09,1.0,stretched)) * (1.0-smoothstep(.63,1.0,abs(shape.y)));
		flake = tuft * (.09 + .08*lamplight) * mix(1.0,.21,snowfall_detail);
		if(ground_flow) {
			float grains=.68+.32*sin(13.*shape.y+TIME*.83+6.*shape.x);
			flake=tuft*grains*(.042+.24*gust_strength)*(.25+.75*daylight+1.65*lamplight);
		}
	}
	if (near_fade*flake < 0.009) {
		discard;
	}
	ALBEDO = mix(COLOR.rgb*vec3(.79,.85,.94),light_tint,lamplight*.88);
	ALPHA = min(.88, flake * COLOR.a * near_fade * flake_opacity * (.70+(.75+.29*snowfall_detail)*lamplight));
	if(ground_flow) { ALPHA*=mix(.23,1.,max(daylight,lamplight)); }
}
