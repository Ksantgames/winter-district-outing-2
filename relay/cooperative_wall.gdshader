shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D masonry : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D plaster : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wear : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool roof_slabs = false;
uniform bool service_limewash = false;
varying vec3 world;
varying vec3 axis;
void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	axis=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	vec2 p=vec2(abs(axis.x)>.65 ? world.z : world.x,world.y-4.7);
	vec3 brick=texture(masonry,p*vec2(.36,.385)).rgb;
	vec3 mineral=texture(plaster,p*.49).rgb;
	float pores=texture(wear,p*.41).r;
	float chips=texture(wear,p*1.41).r;
	float rib=dot(brick,vec3(.28,.6,.12));
	float chalk=dot(mineral,vec3(.28,.6,.12));
	float lower=1.-smoothstep(1.09,1.12,p.y+(chips-.5)*.045);
	float patch=texture(plaster,p*.24+vec2(.2,.8)).r;
	float exposed=smoothstep(.25,.68,.34*pores+.27*chips+.63*clamp((rib-.13)*3.,0.,1.));
	float abrasion=smoothstep(.42,.69,exposed*.75+smoothstep(.17,.37,patch)*.25);
	float damp=(1.-smoothstep(.06,.68,p.y))*smoothstep(.27,.58,pores);
	vec3 dusted=mix(brick,vec3(rib),.46)*vec3(.76,.79,.78);
	vec3 upper=mix(dusted,vec3(.30,.253,.20),.22+.24*smoothstep(.16,.33,chalk));
	if(service_limewash){
		float lime=.32+.29*smoothstep(.14,.37,patch);
		vec3 chalked=vec3(.34,.34,.31)*(.57+.69*smoothstep(.03,.54,rib))*mix(.83,1.13,pores);
		upper=mix(upper,chalked,lime);
	}
	vec3 enamel=vec3(.047,.105,.126)*(.65+.62*chalk+.26*pores);
	ALBEDO=mix(upper,mix(enamel,brick*vec3(.76,.74,.73),abrasion*.88),lower)*(1.-damp*.41);
	ROUGHNESS=mix(.86,.61+.19*abrasion,lower)*(1.-damp*.16);
	float relief=rib*(.015+.009*abrasion)+chips*.0018;
	if (roof_slabs) {
		vec2 roof=world.xz;
		vec2 tile=roof/vec2(1.48,3.8);
		vec2 seams=(.5-abs(fract(tile)-.5))*vec2(1.48,3.8);
		float groove=1.-smoothstep(.004,.023,min(seams.x,seams.y));
		vec3 stone=texture(plaster,roof*.61).rgb;
		float grit=texture(wear,roof*2.2).g;
		float row=fract(sin(dot(floor(tile),vec2(21.3,17.4)))*7921.);
		ALBEDO=stone*vec3(.74,.67,.60)*mix(.83,1.18,row)*(1.-.63*groove);
		ROUGHNESS=clamp(.65+.30*grit-.12*stone.r,.48,.93);
		relief=stone.r*.016+grit*.0018-groove*.003;
	}
	vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX),rx=cross(dy,NORMAL),ry=cross(NORMAL,dx);
	float det=dot(dx,rx);
	NORMAL=normalize(abs(det)*NORMAL-sign(det)*(dFdx(relief)*rx+dFdy(relief)*ry));
}
