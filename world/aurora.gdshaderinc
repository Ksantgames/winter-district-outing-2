float aurora_hash(float cell) {
	return fract(sin(cell * 127.1 + 19.3) * 43758.5453);
}

float aurora_noise(float at) {
	float cell = floor(at);
	float t = fract(at);
	return mix(aurora_hash(cell), aurora_hash(cell + 1.0), t*t*(3.0-2.0*t));
}

float curtain_fold(float x, float time, float offset) {
	return .163*sin(x*4.7+time*.112+offset)
		+ .116*sin(x*10.1-time*.085+offset)
		+ .044*sin(x*19.0+time*.29+.37*offset);
}

vec3 auroral_sheet(vec3 ray, float time, float distance, float turn, float offset) {
	vec2 axis = vec2(sin(turn), -cos(turn));
	vec2 side = vec2(cos(turn), sin(turn));
	float facing = dot(ray.xz, axis);
	if (facing < 0.27 || ray.y < 0.077) {
		return vec3(0.0);
	}

	float angle = dot(ray.xz, side) / facing;
	float zenith = ray.y / facing;
	float start = distance - 0.355;
	float previous = start - distance - curtain_fold(start*angle,time,offset);
	vec3 light = vec3(0.0);
	for (int i = 1; i <= 14; i++) {
		float at = start + float(i)*0.0507;
		float edge = at - distance - curtain_fold(at*angle,time,offset);
		if (previous*edge < 0.0) {
			float intersection = at - 0.0507 * abs(edge)/(abs(previous)+abs(edge));
			float across = intersection*angle;
			float fold = sin(across*3.6+offset*.81+time*.094);
			float branch = smoothstep(-.62,.89,fold) * (.095+.016*offset);
			float bottom = .192 + offset*.026 + .110*sin(across*1.91+offset*.57)
				+.085*across + .033*sin(across*7.5+time*.24)+branch;
			float height = intersection*zenith - bottom;
			float envelope = 1.0-smoothstep(0.49+offset*0.09,1.58+offset*0.19,abs(across+0.13));
			float slow = aurora_noise(across*15.0+time*0.28+offset*13.0);
			float ridges = aurora_noise(across*81.0-time*0.46+height*3.8);
			float gaps = smoothstep(.17,.65,aurora_noise(across*5.4+offset*4.7-time*.042));
			float breaks = .29+.71*smoothstep(.12,.62,aurora_noise(across*2.96-offset*8.12));
			float filaments = mix(.30,1.45,slow) * mix(.63,1.27,ridges) * mix(.18,1.0,gaps)*breaks;
			float violet = exp(-abs(height-.155)/(.024+.053*slow)) * smoothstep(.049,.115,height);
			float green = smoothstep(-.008,.013,height) * exp(-max(height-.015,0.0)/(.019+.059*slow));
			float upper = smoothstep(.057,.19,height) * exp(-max(height-.137,0.0)/.18);
			upper *= 1.0-smoothstep(0.32,0.65,height);
			float edge_brightness = mix(0.72,1.26,1.0-smoothstep(0.008,0.043,abs(edge-previous)));
			vec3 color = vec3(.033,1.10,.54)*green + vec3(.42,.14,.77)*violet*.46
				+ vec3(.14,.07,.33)*upper*.19;
			light += color*envelope*filaments*edge_brightness;
		}
		previous = edge;
	}
	return light * smoothstep(0.27,0.45,facing);
}

vec3 polar_lights(vec3 ray, float t) {
	vec3 near_sheet = auroral_sheet(ray,t,0.93,-0.15,0.2);
	vec3 high_sheet = auroral_sheet(ray,t,1.25,.51,2.70)*.80;
	vec3 west_sheet = auroral_sheet(ray,t,1.04,-1.35,1.31)*1.10;
	return near_sheet + high_sheet + west_sheet;
}
