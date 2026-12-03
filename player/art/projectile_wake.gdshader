shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D scene_color : hint_screen_texture, filter_linear, repeat_disable;
instance uniform float wake_strength = 1.0;
varying vec2 flow_axis;

void vertex() {
	vec3 center = NODE_POSITION_VIEW;
	vec3 heading = (VIEW_MATRIX*vec4(-MODEL_MATRIX[2].xyz,0.0)).xyz;
	flow_axis = normalize(heading.xy+vec2(.0003,.0001));
	vec2 side = vec2(-flow_axis.y,flow_axis.x);
	float angle = mix(.28,1.0,smoothstep(.04,.69,length(heading.xy)));
	center.xy += flow_axis * VERTEX.x * angle + side * VERTEX.y;
	POSITION = PROJECTION_MATRIX * vec4(center,1.0);
}

void fragment() {
	vec2 origin = UV*2.0-1.0;
	float oval = dot(origin,origin);
	float ridge = exp(-7.*abs(oval-.32));
	float region = ridge * (1.0-smoothstep(.53,1.0,oval));
	float shear = sin(origin.x*10.4-abs(origin.y)*4.5+TIME*29.0);
	vec2 side = vec2(-flow_axis.y,flow_axis.x);
	vec2 displacement = (side*(origin.y*1.04+shear*.31)+flow_axis*origin.x*.27)
		* (7.5*wake_strength)/VIEWPORT_SIZE;
	vec3 deflected = textureLod(scene_color,SCREEN_UV+displacement,0.).rgb;
	vec3 diffuse = textureLod(scene_color,SCREEN_UV+displacement*.38,0.).rgb;
	ALBEDO = mix(deflected,diffuse,.38);
	ALPHA = region*wake_strength*.62;
}
