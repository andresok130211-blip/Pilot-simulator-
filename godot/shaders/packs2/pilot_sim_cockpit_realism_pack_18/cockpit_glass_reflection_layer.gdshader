shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D glass_normal : hint_normal;
uniform sampler2D reflection_pattern;
uniform vec4 glass_tint : source_color = vec4(0.42, 0.58, 0.66, 1.0);
uniform float reflection_strength : hint_range(0.0, 1.0) = 0.28;
uniform float fresnel_power : hint_range(0.5, 8.0) = 3.5;
uniform float glass_roughness : hint_range(0.0, 1.0) = 0.08;

void fragment() {
    float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), fresnel_power);
    float pattern = texture(reflection_pattern, UV).r;
    vec3 reflected_tint = glass_tint.rgb * pattern * fresnel * reflection_strength;
    ALBEDO = glass_tint.rgb * 0.08 + reflected_tint;
    NORMAL_MAP = texture(glass_normal, UV).rgb;
    ROUGHNESS = glass_roughness;
    METALLIC = 0.0;
    SPECULAR = 0.95;
    ALPHA = 0.22 + fresnel * 0.48;
}
