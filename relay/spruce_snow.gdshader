shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D crust : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_p;
varying vec3 world_n;

void vertex() {
    world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_n = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
    vec2 p = world_p.xz + world_p.y * vec2(.37, -.23);
    vec4 pocket = texture(crust, p * .72);
    vec4 grain = texture(crust, vec2(-p.y, p.x) * 2.96 + vec2(.23, .63));
    float up = normalize(world_n).y;
    float cover = smoothstep(-.47, .65, up + (pocket.b - .5) * .85);
    float crumbs = smoothstep(.20, .79, grain.b * .58 + pocket.a * .42);
    vec3 shaded = mix(vec3(.115, .142, .135), vec3(.29, .33, .34), crumbs);
    vec3 packed = mix(vec3(.39, .44, .47), vec3(.72, .76, .77), crumbs);
    ALBEDO = mix(shaded, packed, cover);
    ROUGHNESS = .87 + grain.a * .11;
    SPECULAR = .23;
    NORMAL_MAP = vec3(.5 + (grain.rg - .5) * .36, 1.0);
}
