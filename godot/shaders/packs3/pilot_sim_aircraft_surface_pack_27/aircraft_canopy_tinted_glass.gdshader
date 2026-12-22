shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec4 glass_tint : source_color = vec4(0.18, 0.27, 0.31, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.32;
uniform float roughness : hint_range(0.0, 1.0) = 0.12;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.15;
uniform float fresnel_strength : hint_range(0.0, 1.0) = 0.55;
uniform float fresnel_power : hint_range(0.5, 8.0) = 3.0;

void fragment() {
    float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), fresnel_power);
    ALBEDO = mix(glass_tint.rgb, vec3(0.65, 0.78, 0.85), fresnel * fresnel_strength);
    ROUGHNESS = roughness;
    METALLIC = metallic_value;
    ALPHA = opacity + fresnel * 0.18;
}
