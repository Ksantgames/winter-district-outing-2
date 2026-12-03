uniform sampler2D crust_field : filter_linear_mipmap_anisotropic, repeat_enable;

// RG is the measured surface slope. B is cavity height and A is crystalline grain.
vec4 winter_crust(vec2 p) {
    vec2 uv = p / 4.8;
    vec4 bed = texture(crust_field, uv);
    vec4 chips = texture(crust_field, vec2(-uv.y,uv.x)*2.71 + vec2(.38,.17));
    vec2 slope = (bed.rg-.5)*1.46 + vec2(chips.g-.5,.5-chips.r)*.61;
    return vec4(slope, bed.b*.71+chips.b*.29, chips.a*.62+bed.a*.38);
}

vec3 wind_packed_snow(vec2 p, vec3 crystals, vec4 crust) {
    float grain = dot(crystals, vec3(.299,.587,.114));
    float mantle = .5+.5*sin(p.x*.081+p.y*.047+2.3*sin(p.y*.051));
    float pores = smoothstep(.16,.84,crust.b);
    vec3 snow = mix(vec3(.32,.365,.41),vec3(.77,.82,.86),grain*.43+mantle*.19+pores*.32);
    return snow*(.85+.22*pores+.07*crust.a);
}
