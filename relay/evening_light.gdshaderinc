#include "res://world/aurora.gdshaderinc"

const vec3 EVENING_SUN = vec3(.721, .136, -.679);

float cloud_hash(vec2 p) {
    vec3 q = fract(p.xyx * vec3(.1031,.11369,.13787));
    q += dot(q,q.yzx+19.19);
    return fract((q.x+q.y)*q.z);
}

float sky_noise(vec2 p) {
    vec2 i=floor(p), f=fract(p);
    f=f*f*(3.-2.*f);
    return mix(mix(cloud_hash(i),cloud_hash(i+vec2(1.,0.)),f.x),
               mix(cloud_hash(i+vec2(0.,1.)),cloud_hash(i+1.),f.x),f.y);
}

// Integrate a finite-thickness luminous curtain. Smooth distance weighting lets a
// fold taper away even when the ray grazes it between two integration samples.
vec3 winter_curtain(vec3 ray,float time,float distance,float heading,float phase) {
    vec2 axis=vec2(sin(heading),-cos(heading));
    float facing=dot(ray.xz,axis);
    if (facing<.22 || ray.y<.035) { return vec3(0.); }
    float lateral=dot(ray.xz,vec2(-axis.y,axis.x))/facing;
    float slope=ray.y/facing;
    vec3 light=vec3(0.);
    for (int i=0;i<14;i++) {
        float s=distance-.38+(float(i)+.5)*.0543;
        float x=s*lateral;
        float edge=s-distance-curtain_fold(x,time,phase);
        float column=exp(-430.*edge*edge);
        float filament=aurora_noise(x*43.-time*.23+phase);
        float broken=.34+.66*aurora_noise(x*6.2+phase*2.+time*.056);
        float hem=.207+.097*sin(x*2.7+phase)+.055*x+.030*sin(x*6.4+time*.12);
        float h=s*slope-hem;
        float veil=exp(-max(0.,h)/(.047+.064*filament))*smoothstep(-.037,.018,h);
        float violet=exp(-abs(h-.154)/.063)*smoothstep(.028,.115,h);
        float ends=1.-smoothstep(.58,1.76,abs(x+.16));
        light+=column*ends*broken*(.40+.60*filament)*
            (vec3(.034,.65,.34)*veil+vec3(.20,.059,.37)*violet);
    }
    return light*smoothstep(.22,.57,facing)*.50;
}

// Project two continuous advecting cloud layers onto the hemisphere. The same
// radiance function is sampled by the moving water and by the sky cubemap.
vec3 winter_radiance(vec3 direction, float time, float dusk) {
    vec3 ray=normalize(direction);
    float h=max(ray.y,0.);
    float altitude=1.-exp(-4.2*h);
    float facing=max(dot(ray, normalize(EVENING_SUN)),0.);
    vec3 blue=mix(vec3(.108,.128,.203),vec3(.012,.029,.074),altitude);
    float afterglow=exp(-abs(h-.095)*8.6)*pow(facing,2.25);
    blue+=vec3(1.46,.222,.036)*afterglow;
    vec3 night=mix(vec3(.015,.026,.046),vec3(.004,.012,.030),altitude);
    vec3 air=mix(night,blue,dusk);
    vec2 horizon=ray.xz/max(length(ray.xz),.03);
    float height_angle=asin(clamp(h,0.,1.));
    vec2 p=vec2(dot(horizon,vec2(.80,.60))*5.2+dot(horizon,horizon.yx)*1.3,
                sqrt(height_angle+.045)*22.+dot(horizon,vec2(-.76,.29))*.95);
    p+=time*vec2(.005,-.002);
    float warp=sky_noise(p*.29);
    p+=vec2(1.7*warp,1.10*warp+.54*sky_noise(p*.76));
    // Sample a second, finite cloud deck in horizontal world coordinates. Its
    // apparent puffs shrink towards the horizon and break up the long wind rows.
    vec2 deck=ray.xz/(.080+h)*2.8+vec2(time*.004,-time*.0028);
    vec2 wind=vec2(dot(deck,vec2(.93,.37)),dot(deck,vec2(-.37,.93)));
    wind=wind*vec2(.77,2.52)+vec2(0.,2.3*sky_noise(wind*.26));
    float rolls=sky_noise(p*vec2(.81,2.10));
    float billows=.42*sky_noise(wind*2.5)+.28*sky_noise(wind*5.1+3.8)
                +.19*sky_noise(wind*10.4-2.7)+.11*sky_noise(wind*21.1+1.5);
    float clouds=.32*rolls+.24*sky_noise(p*vec2(2.07,5.48)+4.3)+.44*billows;
    float sheet=smoothstep(.36,.665,clouds)*smoothstep(.008,.045,h)*(1.-smoothstep(.68,.995,h));
    vec3 cloud_color=mix(vec3(.009,.015,.029),mix(vec3(.022,.031,.066),
          vec3(.18,.042,.063),pow(facing,1.9)*exp(-h*1.3)),dusk);
    float sunface=clamp(.53+(sky_noise(wind*2.5+vec2(-.19,.43))-sky_noise(wind*2.5))*2.7,.12,1.);
    float edge=smoothstep(.17,.46,rolls)*(1.-smoothstep(.47,.67,clouds))*sunface;
    float low_sun=dusk*pow(facing,2.15)*exp(-h*1.56);
    cloud_color+=vec3(.89,.151,.054)*low_sun*edge*(.40+1.07*billows);
    vec3 rotated=vec3(ray.z,ray.y,-ray.x);
    vec3 aurora=winter_curtain(rotated,time*.49,.94,-.15,.20)
            +winter_curtain(rotated,time*.49,1.26,.51,2.7)*.63
            +winter_curtain(rotated,time*.49,1.04,-1.35,1.31)*.76;
    // At sunset the brighter lower sky washes out the curtain facing the sun.
    // In the dark part of the hemisphere and at night its folds stay visible.
    float daylight_veil=smoothstep(.22,.82,dusk)*(.77+.21*facing);
    air+=aurora*mix(.97,.16,daylight_veil)*smoothstep(.04,.18,h);
    float angle=max(0.,1.-facing);
    air+=dusk*(vec3(.80,.233,.044)*exp(-angle*116.)+
        vec3(2.5,.69,.085)*exp(-angle*1390.)+
        vec3(8.9,3.8,.72)*(1.-smoothstep(.000018,.000062,angle)));
    return mix(air,cloud_color,sheet*.89);
}
