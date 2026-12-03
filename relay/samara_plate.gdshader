shader_type spatial;
uniform sampler2D plate_print : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
varying vec2 plate_uv;
void vertex() {
    float width = VERTEX.z > 0. ? VERTEX.x : -VERTEX.x;
    plate_uv = vec2(.5 + width/.456, (.515-VERTEX.y)/.098);
}
void fragment() {
    ALBEDO = texture(plate_print, plate_uv).rgb;
    METALLIC = .14;
    ROUGHNESS = .59;
}
