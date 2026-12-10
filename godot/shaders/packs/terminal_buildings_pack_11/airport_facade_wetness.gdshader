shader_type spatial;
uniform sampler2D base_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D base_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D wet_mask : repeat_enable, filter_linear_mipmap;
uniform float rain_wetness : hint_range(0.0, 1.0) = 0.6;
uniform float dry_roughness : hint_range(0.0, 1.0) = 0.78;
uniform float wet_roughness : hint_range(0.02, 1.0) = 0.16;
void fragment() {
    float mask = texture(wet_mask, UV).r * rain_wetness;
    ALBEDO = texture(base_albedo, UV).rgb;
    NORMAL_MAP = texture(base_normal, UV).rgb;
    ROUGHNESS = mix(dry_roughness, wet_roughness, mask);
    METALLIC = mask * 0.08;
}