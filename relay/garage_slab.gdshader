shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D mineral : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D pores : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wear_map : repeat_disable, filter_linear_mipmap_anisotropic;
uniform vec3 origin;
uniform bool service_hall=false;
uniform vec4 lamp_centres[7];
uniform vec4 lamp_colours[7];
uniform vec2 lamp_axes[7];
varying vec3 world;
void vertex() { world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment() {
	vec2 p = world.xz-origin.xz;
	if(service_hall){
		p=vec2(p.y+3.60,(p.x-7.77)*.80);
	}
	vec3 use_marks = texture(wear_map,(p+vec2(7.9,4.15))/vec2(15.8,14.5)).rgb;
	vec2 uv = world.xz*.58;
	vec3 slab = texture(mineral,uv).rgb;
	vec3 grit = texture(pores,uv*.78).rgb;
	float aggregate = texture(mineral,p*2.35).g;
	float porosity = smoothstep(.10,.34,aggregate);
	float frost = (1.-smoothstep(-2.95,-.15,p.y+(grit.r-.5)*1.23))*.6;
	float oil = 1.-smoothstep(.65,1.4,length((p-vec2(3.82,3.54))*vec2(.72,.57))+(grit.r-.5)*1.73);
	float track = 1.-smoothstep(.12,.25,abs(abs(p.x-3.70)-.75)+(grit.r-.5)*.24);
	frost *= 1.-track*.79;
	float damp=texture(pores,p*vec2(.17,.21)+vec2(.4,.1)).r;
	float stripe=abs(abs(p.x-(3.70+.14*sin(p.y*.35)))-.75);
	float path=(1.-smoothstep(.085,.18,stripe+(grit.r-.5)*.12))*(1.-smoothstep(5.4,6.8,p.y));
	float tread=.62+.38*smoothstep(-.4,.4,cos(p.y*48.+sign(p.x-3.70)*stripe*31.));
	float slush=smoothstep(.48,.68,damp+.15*porosity)*smoothstep(2.2,3.8,p.x)*(1.-smoothstep(4.,8.,p.y));
	vec3 color = mix(slab*vec3(.56,.51,.44),vec3(.040,.034,.027),oil*.81);
	color=mix(color,vec3(.048,.043,.037),path*tread*.60+slush*.16);
	// Wheel guides survive as flecks of old ochre beneath the service traffic.
	float stripe_paint=(1.-smoothstep(.012,.035,abs(abs(p.x-3.695)-1.285)))*
		smoothstep(-1.5,-1.23,p.y)*(1.-smoothstep(6.99,7.53,p.y))*smoothstep(.42,.65,damp+.29*porosity);
	color=mix(color,vec3(.35,.25,.108),stripe_paint*.54);
	vec2 run=p-vec2(4.02,4.27);
	float stain=smoothstep(.86,.95,1.13-length(run*vec2(.73,.38))*.36+(grit.r-.5)*.49+(damp-.5)*.64);
	vec2 bench_drip=p-vec2(6.38,1.29);
	float seep=1.-smoothstep(.33,.91,length(bench_drip*vec2(1.41,.84))+(porosity-.47)*.92);
	float perimeter=smoothstep(6.62,7.68,abs(p.x))*.44+smoothstep(9.0,10.05,p.y)*.32;
	color*=1.-perimeter*(.5+.43*porosity);
	color=mix(color,vec3(.038,.031,.023),max(stain*.76,seep*.81));
	float film = clamp(use_marks.r*(1.15-.33*porosity)+oil*.47+seep*.32,0.,1.);
	film *= 1.-.73*use_marks.b;
	if(service_hall){
		float wet_track=smoothstep(.35,.68,damp+.15*grit.b);
		film=clamp(.19*film+(.42+.35*wet_track)*(.30+.70*wet_track)+.12*path,0.,.94);
		frost=0.;
	}
	color *= 1.-.40*use_marks.g;
	color *= mix(.91,1.12,porosity);
	ALBEDO = mix(color*(1.-film*.23),vec3(.36,.38,.375),frost*(.54+.43*porosity));
	ALBEDO *= 1.-use_marks.b*.28;
	ROUGHNESS = mix(.70+.22*porosity,.11+.13*porosity,film);
	SPECULAR = .42;
	vec2 slopes = (texture(pores,p*1.11).rg-vec2(.58,.47))*.64
		+(texture(pores,p*3.94+vec2(.38,.57)).rg-vec2(.58,.47))*.24;
	vec3 film_normal=normalize(vec3(slopes.x,1.,slopes.y));
	NORMAL=normalize(mat3(VIEW_MATRIX)*film_normal);
	vec3 ray=normalize(world-CAMERA_POSITION_WORLD);
	vec3 reflected=reflect(ray,film_normal);
	if (film>.055 && reflected.y>.09) {
		vec3 direct=vec3(0.);
		for (int i=0;i<7;i++) {
			float travel=(lamp_centres[i].y-world.y)/reflected.y;
			vec2 delta=world.xz+reflected.xz*travel-lamp_centres[i].xz;
			vec2 segment=lamp_axes[i];
			delta-=segment*clamp(dot(delta,segment)/max(dot(segment,segment),.0001),-1.,1.);
			float radius=.095+travel*mix(.079,.022,film);
			float d2=dot(delta,delta)/(radius*radius);
			float source=exp(-d2)+.10*exp(-d2*.09);
			direct+=lamp_colours[i].rgb*source*lamp_centres[i].w;
		}
		float angle=.23+.77*pow(1.-clamp(-dot(ray,film_normal),0.,1.),2.);
		EMISSION=min(vec3(6.),direct)*angle*film*(.52+.95*porosity);
	}
}
