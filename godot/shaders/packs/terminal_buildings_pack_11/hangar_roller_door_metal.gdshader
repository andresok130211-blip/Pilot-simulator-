shader_type spatial;
uniform sampler2D door_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D door_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float rib_frequency = 24.0;
uniform float rib_depth : hint_range(0.0, 0.2) = 0.045;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.82;
void fragment() {
    vec2 uv = UV;
    float rib = sin(uv.y * rib_frequency * 6.28318) * rib_depth;
    vec2 detail_uv = uv + vec2(0.0, rib);
    ALBEDO = texture(door_albedo, detail_uv).rgb;
    NORMAL_MAP = texture(door_normal, detail_uv).rgb;
    ROUGHNESS = 0.42;
    METALLIC = metallic_value;
}