shader_type spatial;
uniform sampler2D blade_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D blade_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D blade_roughness : repeat_enable, filter_linear_mipmap;
uniform vec3 alloy_tint : source_color = vec3(0.72, 0.75, 0.78);
uniform float metallic_value : hint_range(0.0, 1.0) = 0.92;
void fragment() {
    ALBEDO = texture(blade_albedo, UV).rgb * alloy_tint;
    NORMAL_MAP = texture(blade_normal, UV).rgb;
    ROUGHNESS = texture(blade_roughness, UV).r;
    METALLIC = metallic_value;
}