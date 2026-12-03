uniform sampler2D trail_map : repeat_disable, filter_linear;
uniform vec2 trail_origin;
uniform float trail_metres = 0.;
uniform float night_sky = 0.;

float boot_depth(vec2 uv) {
    return dot(texture(trail_map,uv).rgb,vec3(-.052,.019,-.027));
}

void settle_bootprint(vec2 p,float snow,mat3 view,inout vec3 color,inout vec3 normal,inout float roughness) {
    if(trail_metres<=0. || snow<=.02) { return; }
    vec2 uv=(p-trail_origin)/trail_metres;
    if(any(lessThan(uv,vec2(.002))) || any(greaterThan(uv,vec2(.998)))) { return; }
    vec3 tread=texture(trail_map,uv).rgb*snow;
    if(tread.r+tread.g+tread.b<.004) { return; }
    color*=mix(vec3(1.),vec3(.58,.68,.78),max(tread.r,.37*tread.b));
    color+=vec3(.095,.106,.112)*tread.g*(1.-tread.r);
    vec2 texel=1./vec2(textureSize(trail_map,0));
    vec2 gradient=vec2(boot_depth(uv+vec2(texel.x,0.))-boot_depth(uv-vec2(texel.x,0.)),
                       boot_depth(uv+vec2(0.,texel.y))-boot_depth(uv-vec2(0.,texel.y)))/(2.*texel*trail_metres);
    normal=normalize(normal-view*vec3(gradient.x,0.,gradient.y)*snow);
    roughness=mix(roughness,max(.34,roughness*.76),tread.r);
}
