shader_type spatial;
uniform sampler2D nozzle_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D nozzle_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D heat_tint_mask : repeat_enable, filter_linear_mipmap;
uniform vec3 cool_alloy : source_color = vec3(0.48, 0.51, 0.54);
uniform vec3 hot_alloy : source_color = vec3(0.32, 0.22, 0.16);
uniform float heat_tint : hint_range(0.0, 1.0) = 0.3;
void fragment() {
    float h = texture(heat_tint_mask, UV).r * heat_tint;
    ALBEDO = mix(texture(nozzle_albedo, UV).rgb * cool_alloy, hot_alloy, h);
    NORMAL_MAP = texture(nozzle_normal, UV).rgb;
    METALLIC = 0.94;
    ROUGHNESS = mix(0.28, 0.48, h);
}