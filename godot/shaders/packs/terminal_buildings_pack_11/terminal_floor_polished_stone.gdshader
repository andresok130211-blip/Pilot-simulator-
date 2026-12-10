shader_type spatial;
uniform sampler2D stone_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D stone_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D stone_roughness : repeat_enable, filter_linear_mipmap;
uniform float tile_scale = 2.0;
uniform float polish : hint_range(0.0, 1.0) = 0.7;
void fragment() {
    vec2 uv = UV * tile_scale;
    ALBEDO = texture(stone_albedo, uv).rgb;
    NORMAL_MAP = texture(stone_normal, uv).rgb;
    ROUGHNESS = mix(texture(stone_roughness, uv).r, 0.12, polish);
    METALLIC = 0.04;
}