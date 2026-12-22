shader_type spatial;
render_mode blend_mix, cull_back;

uniform vec4 reflection_tint : source_color = vec4(0.55, 0.72, 0.78, 1.0);
uniform vec4 base_water : source_color = vec4(0.015, 0.09, 0.13, 1.0);
uniform float fresnel_power : hint_range(0.5, 8.0) = 4.0;
uniform float fresnel_strength : hint_range(0.0, 1.0) = 0.72;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.1;

void fragment() {
    float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), fresnel_power);
    ALBEDO = mix(base_water.rgb, reflection_tint.rgb, fresnel * fresnel_strength);
    ROUGHNESS = roughness_value;
    METALLIC = 0.12;
    SPECULAR = 0.9;
}
