shader_type spatial;
uniform sampler2D metal_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D metal_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D soot_mask : repeat_enable, filter_linear_mipmap;
uniform vec3 soot_color : source_color = vec3(0.12, 0.13, 0.14);
uniform float soot_strength : hint_range(0.0, 1.0) = 0.35;
void fragment() {
    float soot = texture(soot_mask, UV).r * soot_strength;
    ALBEDO = mix(texture(metal_albedo, UV).rgb, soot_color, soot);
    NORMAL_MAP = texture(metal_normal, UV).rgb;
    ROUGHNESS = mix(0.32, 0.72, soot);
    METALLIC = 0.88;
}