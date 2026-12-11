shader_type spatial;
uniform sampler2D base_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D streak_mask : repeat_enable, filter_linear_mipmap;
uniform float rain_amount : hint_range(0.0, 1.0) = 0.5;
uniform float streak_scale = 2.0;
void fragment() {
    vec2 uv = UV * vec2(streak_scale, 1.0);
    float streak = texture(streak_mask, uv).r * rain_amount;
    ALBEDO = texture(base_tex, UV).rgb;
    NORMAL_MAP = texture(normal_tex, UV).rgb;
    ROUGHNESS = mix(0.68, 0.13, streak);
    METALLIC = 0.08 * streak;
}