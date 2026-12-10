shader_type spatial;
uniform sampler2D metal_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D metal_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D metal_roughness : repeat_enable, filter_linear_mipmap;
uniform float uv_scale = 4.0;
uniform float brushed_strength : hint_range(0.0, 1.0) = 0.5;
void fragment() {
    vec2 uv = UV * vec2(uv_scale, uv_scale * 0.22);
    ALBEDO = texture(metal_albedo, uv).rgb;
    NORMAL_MAP = texture(metal_normal, uv).rgb;
    ROUGHNESS = texture(metal_roughness, uv).r;
    METALLIC = mix(0.65, 0.95, brushed_strength);
}