shader_type sky;
#include "res://relay/evening_light.gdshaderinc"
uniform sampler2D terrain_strip : filter_linear_mipmap, repeat_enable;
uniform float dusk_amount : hint_range(0.0, 1.0) = 0.0;
uniform float motion_rate : hint_range(.1, 5.) = 1.;
void sky() {
    vec3 d=EYEDIR;
    vec2 uv=vec2(atan(d.x,-d.z)/TAU+.5,.5-asin(clamp(d.y,-1.,1.))/PI);
    float elevation = asin(clamp(d.y, -1.0, 1.0));
    vec3 sky_color = winter_radiance(d, TIME*motion_rate, dusk_amount);
    // R is snow-facing slope, G is aerial distance, B is spruce cover, A is the skyline.
    float ridge_v = clamp((.148 - elevation) / (.148 + .046), .004, .996);
    vec4 relief = texture(terrain_strip, vec2(uv.x, ridge_v));
    vec3 winter_slope = mix(vec3(.046,.056,.078), vec3(.18,.176,.238), relief.g);
    winter_slope *= mix(.70,1.22,relief.r);
    winter_slope *= mix(1.0, .54 + .25*relief.g, relief.b);
    vec3 night_slope = vec3(.0014,.0020,.0029) * (.38 + relief.g*1.25) * (1.0 - .41*relief.b);
    float coverage = relief.a * (1.0 - smoothstep(.14, .148, elevation));
    COLOR = mix(sky_color, mix(night_slope, winter_slope, dusk_amount), coverage);
}
