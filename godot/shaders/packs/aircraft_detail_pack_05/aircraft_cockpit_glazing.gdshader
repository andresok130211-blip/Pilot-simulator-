shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_back;

uniform sampler2D glass_tint_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D glass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 glass_tint : source_color = vec3(0.16, 0.27, 0.34);
uniform float tint_strength : hint_range(0.0, 1.0) = 0.24;
uniform float opacity : hint_range(0.0, 1.0) = 0.22;
uniform float roughness : hint_range(0.0, 1.0) = 0.07;
uniform float metallic : hint_range(0.0, 1.0) = 0.12;
uniform float fresnel_power : hint_range(1.0, 8.0) = 4.5;

void fragment() {
    vec3 tint = texture(glass_tint_tex, UV).rgb;
    float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), fresnel_power);
    ALBEDO = mix(tint, glass_tint, tint_strength) * mix(0.82, 1.18, fresnel);
    NORMAL_MAP = texture(glass_normal, UV).rgb;
    METALLIC = metallic;
    ROUGHNESS = roughness;
    ALPHA = clamp(opacity + fresnel * 0.24, 0.0, 0.72);
}
