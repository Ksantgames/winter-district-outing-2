shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D deposits : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rim_crystals : repeat_disable, filter_linear_mipmap_anisotropic;
varying vec3 pane_point;
varying vec3 pane_normal;
varying vec3 exterior_normal_view;

void vertex() {
	pane_point=VERTEX;
	pane_normal=NORMAL;
	exterior_normal_view=MODELVIEW_NORMAL_MATRIX*NORMAL;
}

vec2 random_cell(vec2 p) {
	vec3 n=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	n+=dot(n,n.yzx+33.33);
	return fract((n.xx+n.yz)*n.zy);
}

// Pivot locations correspond to the existing parked wipers in SamaraCabin.
float sweep(vec2 point, vec2 pivot, float reach, float speck) {
	vec2 d=point-pivot;
	float radius=length(d);
	float angle=atan(d.y,d.x);
	return smoothstep(.015,.16,angle)*(1.-smoothstep(2.40,2.50,angle))
		*smoothstep(.10,.145,radius)*(1.-smoothstep(reach-.012,reach+.009,radius+speck*.008));
}

void fragment() {
	vec3 local_normal=normalize(pane_normal);
	bool windscreen=local_normal.z<-.46 && local_normal.y>.59 && pane_point.z<-.23;
	bool side=abs(local_normal.x)>.80 && abs(pane_point.x)>.47;
	float opacity=.003;
	vec3 glaze=vec3(.060,.081,.090);
	float rough=.79;
	float scatter=0.;
	if (windscreen || side) {
		// Lower and upper edges of the original 17 by 9 pane. Side rails are straight in elevation.
		float centered_x=pane_point.x-.0003904;
		float x2=centered_x*centered_x;
		float ybase=.958729-x2*(.043336+.003203*x2);
		float ytop=1.363436-x2*(.042672+.181109*x2);
		float t=clamp((pane_point.y-ybase)/(ytop-ybase),0.,1.);
		vec2 point=vec2(centered_x,(pane_point.y-ybase)*1.64);
		float half_at_height=.699174-.42360*(pane_point.y-.93668);
		float seal=min(min(point.y,(ytop-pane_point.y)*1.64),half_at_height-abs(centered_x));
		if (side) {
			point=vec2(pane_point.z,pane_point.y-.89);
			seal=min(pane_point.y-.875,1.355-pane_point.y);
		}
		vec3 fleck=texture(deposits,point*5.7).rgb;
		float clump=texture(grain_map,point*8.15).b;
		float needles=texture(deposits,point*vec2(43.,23.)+vec2(.13,.21)).g;
		float edge_width = .015+.012*clump+.011*fleck.g;
		float rim=1.-smoothstep(-.004,edge_width,max(0.,seal)+.011*(1.-fleck.r));
		float wiped=0.;
		if(windscreen) {
			wiped=max(sweep(point,vec2(-.54,-.039),.620,clump),
				sweep(point,vec2(.084,-.033),.617,fleck.g));
			// A blade cannot cross the rubber lip even where the idealised sweep circle overlaps it.
			wiped*=smoothstep(.017,.052,seal);
		}
		float frost=rim*(.09+.47*clump+.30*needles)*(1.-wiped*.84)*smoothstep(.19,.62,needles+.16*clump);
		vec3 crystal=vec3(0.);
		if(windscreen) {
			vec2 seal_uv=vec2(.5+centered_x/(2.*half_at_height),1.-t);
			crystal=texture(rim_crystals,seal_uv).rgb;
			frost=clamp(crystal.r*(1.-wiped*.95),0.,1.);
			scatter=frost*(.65+.65*crystal.g);
		}
		// Isolated beads; derivatives fade unresolved droplets instead of letting
		// them sparkle when viewed from outside at greater distances.
		vec2 coord=point*vec2(96.,83.);
		vec2 cell=floor(coord);
		vec2 seed=random_cell(cell);
		vec2 bead=(fract(coord)-(.24+.52*seed))*vec2(1.0,1.19);
		float pixel=max(fwidth(coord.x),fwidth(coord.y));
		float rad=mix(.064,.255,seed.x*seed.y);
		float distance_from_centre=length(bead);
		float disk=(1.-smoothstep(max(.001,rad-pixel*.44),rad+pixel*.44,distance_from_centre))
			*(1.-smoothstep(.28,.92,pixel))*step(.59,seed.y);
		float boundary=1.-smoothstep(.012,.10,max(0.,seal));
		disk*=mix(.11,.73,boundary)*mix(1.,.22,wiped)*mix(.45,1.,clump);
		if(side) {
			disk*=.20+.48*smoothstep(.35,.68,clump);
		}
		float crescent=disk*smoothstep(-.027,.073,-bead.y+.31*bead.x);
		float arcs=0.;
		if(windscreen) {
			float r=length(point-vec2(-.54,-.039));
			float r2=length(point-vec2(.084,-.033));
			float rings=min(abs(r-.618),abs(r2-.615));
			arcs=(1.-smoothstep(.002,.009,rings))*smoothstep(.05,.24,point.y)*clump;
		}
		vec3 ice=mix(vec3(.18,.22,.245),vec3(.61,.67,.70),needles);
		float deposit=clamp(frost+disk*.64+arcs*.12,0.,1.);
		glaze=mix(glaze,ice,clamp(frost*1.35+disk*.32+crescent*1.65+arcs*.53,0.,1.));
		opacity+=frost*.54+disk*.48+arcs*.055;
		rough=mix(.76,.49,deposit);
		if(windscreen) {
			glaze=mix(glaze,vec3(.62,.72,.80),clamp(frost*2.35+crescent*.51,0.,1.));
			opacity+=frost*.34;
			rough=mix(.67,.29,clamp(frost+crystal.g,0.,1.));
		}
	}
	ALBEDO=glaze;
	ROUGHNESS=rough;
	// Street light enters the ice from the opposite side to the driver.
	if(windscreen) {
		LIGHT_VERTEX=VERTEX+normalize(exterior_normal_view)*.012;
	}
	BACKLIGHT=vec3(.74,.82,.89)*clamp(scatter*3.1,0.,1.);
	SPECULAR=clamp(scatter*.85,0.,.62);
	ALPHA=clamp(opacity,.002,.78);
}
