shader_type spatial;
uniform sampler2D spinner_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D spinner_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float radial_scale = 18.0;
uniform float ring_contrast : hint_range(0.0, 1.0) = 0.35;
void fragment() {
    vec2 p = UV - vec2(0.5);
    float rings = 0.5 + 0.5 * sin(length(p) * radial_scale * 6.28318);
    vec3 base = texture(spinner_albedo, UV).rgb;
    ALBEDO = base * mix(1.0 - ring_contrast, 1.0 + ring_contrast, rings);
    NORMAL_MAP = texture(spinner_normal, UV).rgb;
    METALLIC = 0.9;
    ROUGHNESS = 0.3;
}