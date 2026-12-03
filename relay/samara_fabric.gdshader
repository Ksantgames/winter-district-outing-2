shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D finish_map : repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D stain_map : repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D hide_and_canvas : repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D jacket_cloth : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform vec4 dye : source_color;
uniform vec4 worn_fiber : source_color;
// Headliner, leather, cotton canvas, ribbed wool.
uniform int weave;
uniform bool glove_leather=false;
uniform bool jacket_panel=false;
varying vec3 local_point;
varying vec3 local_facing;

void vertex(){
	local_point=VERTEX;
	local_facing=NORMAL;
}

vec3 planar_sample(sampler2D source,vec3 p,vec3 w){
	return texture(source,p.zy).rgb*w.x+texture(source,p.xz).rgb*w.y+texture(source,p.xy).rgb*w.z;
}

void fragment(){
	vec3 weights=pow(abs(normalize(local_facing)),vec3(3.));
	weights/=max(dot(weights,vec3(1.)),.001);
	vec3 p=local_point;
	float scale=weave==1 ? 2.7 : (weave==2 ? 3.9 : 5.3);
	vec3 grain=planar_sample(finish_map,p*scale,weights);
	vec3 mark=planar_sample(stain_map,p*vec3(2.6,2.,2.8)+vec3(.11,.37,.45),weights);
	vec3 photo=planar_sample(hide_and_canvas,p*(weave==1 ? 3.9 : 3.2)+vec3(.19,.62,.37),weights);
	float mottle=planar_sample(finish_map,p*1.9+vec3(.27,.53,.18),weights).b;
	float tooth=weave==1 ? grain.r : grain.g;
	float wear=smoothstep(.35,.68,.52*mottle+.48*mark.r);
	float relief;
	if(weave==1){
		float scuffs=smoothstep(.49,.81,photo.r)*smoothstep(.30,.70,mottle);
		vec3 hide=mix(dye.rgb,worn_fiber.rgb,.19*wear+.65*scuffs);
		ALBEDO=hide*(.50+.97*photo.r+.20*tooth);
		ROUGHNESS=clamp(.77-.31*photo.b-.13*wear+.07*tooth,.36,.91);
		SPECULAR=.43;
		relief=.00026*tooth+.00048*photo.r;
		if(glove_leather){
			// Cold-worked goatskin: oily creases between dry, abraded raised grain.
			float grain_tips=smoothstep(.57,.84,photo.r);
			ALBEDO=mix(hide,worn_fiber.rgb,grain_tips*.48)*(.40+.93*photo.r+.25*tooth);
			ROUGHNESS=clamp(.54+.24*photo.r-.09*photo.b,.46,.82);
			SPECULAR=.40;
			relief+=.00057*photo.r+.00019*tooth;
			RIM=.13;
			RIM_TINT=.44;
		}
	}else{
		float nap=smoothstep(.33,.72,tooth);
		float fading=(weave==0 ? .27 : .57)*wear;
		float cotton=weave==2 ? .54+.87*photo.g : 1.;
		ALBEDO=mix(dye.rgb,worn_fiber.rgb,fading)*(.79+.31*nap+.10*mark.g)*cotton;
		ROUGHNESS=clamp(.90+.08*mottle-.05*wear,.84,.99);
		SPECULAR=.19;
		relief=(weave==0 ? .00027 : .00051)*tooth+.00015*mottle+(weave==2 ? .00065*photo.g : 0.);
		if(weave==2){
			if(jacket_panel){
				// Map the worn panel of the same jacket used on foot around the sewn sleeve.
				// Its UV moves with the arm while steering or reaching for the gear lever.
				float bolt=.50+.5*sin(UV.y*2.58+.49);
				float wrap=sin(UV.x*3.141593+.22*sin(UV.y*1.90)+.38);
				vec2 cloth_uv=vec2(.18+.69*bolt,.605+(.214+.066*bolt)*wrap);
				vec3 printed=texture(jacket_cloth,cloth_uv).rgb;
				ALBEDO=printed*(.89+.23*nap);
				ROUGHNESS=.75+.14*nap-.07*wear;
			}
			// This UV strip follows the length of the skinned sleeve. Two rows
			// of lockstitch follow the folded seam even when the arm bends.
			float seam_distance=abs(fract(UV.x*.5)-.735);
			float seam=1.-smoothstep(.006,.023,seam_distance);
			float spacing=abs(fract(UV.y*24.)-.5);
			float stitch=(1.-smoothstep(.002,.006,abs(seam_distance-.009)))*(1.-smoothstep(.27,.44,spacing));
			float fray=smoothstep(.53,.80,photo.g);
			ALBEDO=ALBEDO*(1.-.20*seam)+worn_fiber.rgb*(.61*stitch+.13*fray);
			ROUGHNESS-=.16*seam;
			relief+=.0017*seam+.0008*stitch+.00044*photo.g;
			RIM=.30;
			RIM_TINT=.63;
		}
	}
	vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
	vec3 across=cross(dy,NORMAL),along=cross(NORMAL,dx);
	float det=dot(dx,across);
	vec3 slope=(dFdx(relief)*across+dFdy(relief)*along)*sign(det)/max(abs(det),1e-8);
	NORMAL=normalize(NORMAL-clamp(slope,vec3(-.40),vec3(.40)));
}
