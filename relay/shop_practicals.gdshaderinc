// Two metre-scale rows of cabinet lights. Packed powers and positions are supplied
// by the same refrigerator instances that draw the fluorescent glass.
uniform vec4 case_rows[2];
uniform vec4 case_powers[2];
uniform vec4 tubes[6];
uniform vec4 tube_colors[6];

vec3 soft_glint(vec3 color) {
	float peak=max(color.r,max(color.g,color.b));
	return color/(1.+.8*peak);
}

vec3 ceiling_reflection(vec3 world_pos,vec3 ray,float roughness) {
	vec3 result=vec3(0.);
	if(abs(ray.y)<.035){return result;}
	for(int i=0;i<6;i++){
		float travel=(tubes[i].y-world_pos.y)/ray.y;
		if(travel<.03 || travel>16.){continue;}
		vec2 local=world_pos.xz+ray.xz*travel-tubes[i].xz;
		vec2 edge=vec2(max(abs(local.x)-.78,0.),max(abs(local.y)-.10,0.));
		float blur=.10+travel*(.012+.036*roughness);
		float distance2=dot(edge,edge)/(blur*blur);
		float reach=1.-smoothstep(8.,16.,travel);
		result+=tube_colors[i].rgb*tubes[i].w*exp(-distance2)*reach;
	}
	return result;
}

vec3 cold_strip_reflection(vec3 world_pos,vec3 ray,float roughness){
	vec3 result=vec3(0.);
	for(int row=0;row<2;row++){
		bool east=row==0;
		vec3 centre=case_rows[row].xyz;
		float direction=east?ray.x:ray.z;
		if(abs(direction)<.001){continue;}
		float travel=(east?centre.x-world_pos.x:centre.z-world_pos.z)/direction;
		if(travel<.07 || travel>15.){continue;}
		vec3 hit=world_pos+ray*travel-centre;
		float along=east?hit.z:hit.x;
		float blur=.087+travel*(.010+.043*roughness);
		if(abs(along)>4.74+blur*3. || hit.y>.56+blur || hit.y< -2.04-blur){continue;}
		int cabinet=int(clamp(floor(along/2.37+2.),0.,3.));
		float local=along-(float(cabinet)-1.5)*2.37;
		int door=int(clamp(round(local/.79),-1.,1.));
		vec2 h=vec2(max(abs(local-float(door)*.79)-.34,0.),max(abs(hit.y)-.020,0.));
		float horizontal=dot(h,h)/(blur*blur);
		float rail=max(abs(hit.y+.930)-.845,0.);
		float outer=max(abs(abs(local)-1.136)-.009,0.);
		float inner_right=max(abs(local-.444)-.009,0.);
		float inner_left=max(abs(local+.346)-.009,0.);
		bool damaged=cabinet==int(case_rows[row].w);
		float inner=damaged?inner_right:min(inner_left,inner_right);
		vec2 v=vec2(min(inner,outer),rail);
		float vertical=dot(v,v)/(blur*blur*.76);
		float lit=(cabinet==int(case_rows[row].w) && door==0)?.012:1.;
		float image=.69*lit*exp(-horizontal)+.82*exp(-vertical);
		float reach=1.-smoothstep(7.,15.,travel);
		result+=vec3(.76,.91,1.)*image*case_powers[row][cabinet]*1.45*reach;
	}
	return result;
}

// Only directions actually exiting through a glazed opening pick up daylight.
// World coordinates are relative to the inside face of the retail shell.
vec3 shop_aperture(vec3 room,vec3 ray,float roughness,float daylight){
	if(abs(ray.z)<.001){return vec3(0.);}
	bool front=ray.z>0.;
	float travel=((front?6.:-6.)-room.z)/ray.z;
	if(travel<.02 || travel>24.){return vec3(0.);}
	vec2 hit=room.xy+ray.xy*travel;
	float blur=.045+travel*(.010+roughness*.025);
	vec2 ext=front?vec2(10.80,1.04):vec2(1.09,1.31);
	vec2 centre=front?vec2(0.,1.825):vec2(7.,1.31);
	vec2 edge=ext-abs(hit-centre);
	float opening=smoothstep(-blur,blur,min(edge.x,edge.y));
	if(front && abs(hit.x+4.)<1.10 && hit.y<2.64){opening=1.;}
	float transom=front?smoothstep(.018,.052+blur*.27,abs(hit.y-2.57)):1.;
	float mullion=front?smoothstep(.021,.071+blur*.22,abs(fract(hit.x*.5+.5)-.5)*2.):1.;
	float horizon=smoothstep(.44,2.44,hit.y);
	vec3 exterior=mix(vec3(.29,.335,.392),vec3(.64,.77,.94),horizon);
	return exterior*opening*(.55+.45*transom*mullion)*(.055+.80*daylight)
		*(1.-smoothstep(12.,24.,travel));
}
