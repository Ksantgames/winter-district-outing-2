shader_type particles;
render_mode disable_velocity;

uniform vec2 wind_velocity = vec2(2.6, -0.55);
uniform float emitter_span = 34.0;
uniform float gust_strength = 0.0;
uniform sampler2D ground_grid : repeat_disable, filter_linear;
uniform vec2 ground_origin=vec2(-222.,-162.);
uniform bool follow_terrain=false;
uniform float powder_fraction=.115;

vec2 local_ground(vec2 xz) {
	return textureLod(ground_grid,((xz-ground_origin)*.5+vec2(.5))/vec2(textureSize(ground_grid,0)),0.).rg;
}

float scatter(float n) {
	return fract(sin(n*13.71+42.1)*43758.54);
}

void start() {
	float id = float(NUMBER % uint(30000)) + 3.0;
	float spread = mix(17.0, emitter_span, step(0.56, scatter(id+10.0)));
	vec3 offset = vec3((scatter(id)-0.5)*spread, 0.65+scatter(id+1.4)*9.0, (scatter(id+3.5)-0.5)*spread);
	TRANSFORM = mat4(1.0);
	CUSTOM = vec4(scatter(id+6.1)*6.283, scatter(id+8.0), scatter(id+9.2), 0.0);
	if (CUSTOM.y < powder_fraction) {
		offset.y = .24 + scatter(id+12.7)*.48;
	}
	TRANSFORM[3].xyz = EMISSION_TRANSFORM[3].xyz + offset;
	if(follow_terrain && CUSTOM.y<powder_fraction) {
		TRANSFORM[3].y=local_ground(TRANSFORM[3].xz).x+.067+scatter(id+12.7)*.28;
	}
	float scale = mix(0.40, 1.25, CUSTOM.z);
	TRANSFORM[0].x = scale;
	TRANSFORM[1].y = scale;
	TRANSFORM[2].z = scale;
	VELOCITY = vec3(wind_velocity.x, -0.75-CUSTOM.y*0.85, wind_velocity.y);
}

void process() {
	CUSTOM.w += DELTA;
	vec3 pos = TRANSFORM[3].xyz;
	float phase = CUSTOM.x + CUSTOM.w*(1.8 + CUSTOM.y);
	vec2 curl = vec2(sin(phase+pos.z*0.27), cos(phase*0.74+pos.x*0.19));
	vec2 drift = wind_velocity * (0.80+CUSTOM.z*0.38) + curl*(0.57+CUSTOM.y*0.91)*(1.0+gust_strength*2.35);
	VELOCITY.xz = mix(VELOCITY.xz, drift, 1.0-exp(-DELTA*(4.6+CUSTOM.y*2.0)));
	VELOCITY.y = -0.68-CUSTOM.y*0.71 + sin(phase*1.7)*(0.30+gust_strength*1.13);
	vec2 surface=vec2(EMISSION_TRANSFORM[3].y,1.);
	if(follow_terrain && CUSTOM.y < powder_fraction) { surface=local_ground(pos.xz); }
	if (CUSTOM.y < powder_fraction) {
		float height = pos.y - EMISSION_TRANSFORM[3].y;
		if(follow_terrain) {
			float rise=.105+CUSTOM.y*1.15+gust_strength*(.09+.13*CUSTOM.z);
			VELOCITY.y=clamp((surface.x+rise-pos.y)*6.1,-3.6,3.6)+sin(phase*1.38)*(.11+gust_strength*.39);
			VELOCITY.xz+=wind_velocity*gust_strength*.077;
		} else {
			VELOCITY.y = (.41-height)*1.72 + sin(phase*1.38)*(.22+gust_strength*.38);
		}
	}
	TRANSFORM[3].xyz += VELOCITY * DELTA;
	float glint = pow(max(0.0, sin(phase*1.07)),7.0);
	float fade = smoothstep(0.05,0.6,CUSTOM.w) * (1.0-smoothstep(LIFETIME-0.7,LIFETIME,CUSTOM.w));
	float near_ground = smoothstep(-1.0,0.4,TRANSFORM[3].y-EMISSION_TRANSFORM[3].y);
	if(follow_terrain && CUSTOM.y<powder_fraction) {
		near_ground=smoothstep(.005,.072,TRANSFORM[3].y-surface.x)*smoothstep(.055,.60,surface.y);
	}
	COLOR = vec4(mix(vec3(0.61,0.70,0.84), vec3(0.98,1.0,0.94),glint), fade*near_ground*(0.60+glint*0.32));
}
