shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://relay/shop_practicals.gdshaderinc"
uniform sampler2D patina : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tracks : repeat_disable, filter_linear_mipmap_anisotropic;
uniform sampler2D pores : repeat_enable,filter_linear_mipmap_anisotropic;
uniform vec4 aisles[6];
uniform bool shop_front=false;
uniform vec2 basket_pos;
uniform float aperture_daylight=.6;
varying vec3 world;
void vertex() { world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
float unblocked(vec3 ray,float travel){
	vec2 inv=1./(vec2(ray.x>=0.?1.:-1.,ray.z>=0.?1.:-1.)*max(abs(ray.xz),vec2(.0001)));
	float visibility=1.;
	for(int i=0;i<6;i++){
		if(aisles[i].z<.01){continue;}
		vec2 a=(aisles[i].xy-aisles[i].zw-world.xz)*inv;
		vec2 b=(aisles[i].xy+aisles[i].zw-world.xz)*inv;
		vec2 entry=min(a,b),leave=max(a,b);
		float occupied=min(min(leave.x,leave.y),min(travel,1.51/max(ray.y,.05)))-max(0.,max(entry.x,entry.y));
		visibility*=1.-smoothstep(.015,.31,occupied);
	}
	return visibility;
}
void fragment() {
	vec2 p=world.xz-vec2(259.,-76.);
	vec2 tile=p/.48;
	vec2 footprint=max(fwidth(tile),vec2(.001));
	vec2 joint=smoothstep(vec2(.486)-footprint*.5,vec2(.492)+footprint*.5,abs(fract(tile)-.5));
	float gouge=max(joint.x,joint.y)*(1.-smoothstep(.20,.64,max(footprint.x,footprint.y)));
	float stone=texture(patina,p*.71).r;
	float grain=texture(pores,p*2.7).g;
	vec2 track_uv=shop_front?vec2((world.z+84.)/20.,(world.x-258.)/26.):p/vec2(22.,12.);
	vec3 track=texture(tracks,track_uv).rgb;
	float tile_batch=fract(sin(dot(floor(tile),vec2(12.015,36.89)))*14893.33);
	float older_glaze=texture(pores,p*vec2(.31,.52)+vec2(.24,.81)).g;
	float spatter=smoothstep(.53,.72,grain*.71+older_glaze*.29);
	float mottling=clamp(.77+(stone-.215)*2.8,.53,1.18);
	vec3 terrazzo=vec3(.278,.252,.235)*mottling*(.66+.62*grain)*mix(.83,1.14,tile_batch);
	terrazzo=mix(terrazzo,vec3(.112,.081,.055),spatter*.36);
	terrazzo=mix(terrazzo,vec3(.066,.055,.048),gouge*.80);
	float film=texture(pores,p*vec2(.21,.41)+vec2(.29,.64)).r;
	float rivulets=texture(pores,p*vec2(1.38,.52)).g;
	float moisture=film*.37+rivulets*.27+older_glaze*.36+.23*track.g;
	float sole=smoothstep(.035,.65,track.r);
	float scratches=smoothstep(.12,.67,track.b);
	float damp=clamp(.12+track.g*.67+.57*smoothstep(.45,.62,moisture),0.,1.)
		*(1.-.90*gouge)*(1.-.81*sole)*(1.-.67*scratches);
	float grit=sole*mix(.60,.91,rivulets);
	// Light reaching the floor beneath the fixed basket is partly occluded
	// by its base and low sides, including radiance sourced by the room probe.
	float basket_clear=smoothstep(.18,.50,length((world.xz-basket_pos)*vec2(.90,1.22)));
	damp*=mix(.24,1.,basket_clear);
	ALBEDO=mix(terrazzo*(.89-damp*.50),vec3(.031,.024,.019),grit);
	ROUGHNESS=clamp(mix(.75,.34,damp)+gouge*.21+sole*.17,.34,.91);
	SPECULAR=.26;
	vec2 relief=((texture(pores,p*1.14).rg-vec2(.58,.47))*.24
		+(texture(pores,p*4.4).gr-vec2(.47,.58))*.14)*(1.12-.33*damp);
	vec3 wet_normal=normalize(vec3(relief.x,1.,relief.y));
	NORMAL=normalize(mat3(VIEW_MATRIX)*wet_normal);
	vec3 incoming=normalize(world-CAMERA_POSITION_WORLD);
	vec3 reflected=reflect(incoming,wet_normal);
	if (damp>.09 && reflected.y>.09) {
		vec3 direct=vec3(0.);
		for (int i=0;i<6;i++) {
			// Intersect the mirror ray with the actual ceiling fixture. A pair
			// of long tubes produces a directional trace across a shallow puddle.
			float travel=(tubes[i].y-world.y)/reflected.y;
			if (travel<.03 || travel>16.) {continue;}
			vec2 delta=world.xz+reflected.xz*travel-tubes[i].xz;
			vec2 d=vec2(max(abs(delta.x)-.785,0.),abs(abs(delta.y)-.071));
			float spread=.12+travel*(.012+.039*(1.-damp));
			float falloff=dot(d,d)/(spread*spread);
			float image=exp(-falloff)*(1.-smoothstep(8.,16.,travel));
			if (image<.001) {continue;}
			direct+=tube_colors[i].rgb*image*tubes[i].w*unblocked(reflected,travel)*1.25;
		}
		float fresnel=.075+.43*pow(1.-clamp(-dot(incoming,wet_normal),0.,1.),3.);
		float broken_film=smoothstep(.37,.58,rivulets*.58+grain*.42);
		vec3 room=world-vec3(270.,3.335,-70.);
		vec3 cold=cold_strip_reflection(world,reflected,ROUGHNESS);
		vec3 opening=shop_aperture(room,reflected,ROUGHNESS,aperture_daylight);
		direct+=(cold*.50+opening*.47)*unblocked(reflected,21.);
		EMISSION=soft_glint(direct)*fresnel*damp*(.23+.72*broken_film)*(1.-.88*grit);
	}
}
