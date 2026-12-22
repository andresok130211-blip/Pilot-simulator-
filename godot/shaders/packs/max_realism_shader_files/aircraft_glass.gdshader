shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 tint : source_color = vec4(0.48, 0.70, 0.84, 1.0);
uniform float opacity : hint_range(0.02, 1.0) = 0.16;
uniform float roughness : hint_range(0.0, 1.0) = 0.045;
uniform float fresnel_power : hint_range(1.0, 8.0) = 4.2;
uniform float edge_reflection : hint_range(0.0, 1.0) = 0.65;
uniform float dust : hint_range(0.0, 0.3) = 0.025;

void fragment() {
    float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
    float fresnel = pow(1.0 - ndv, fresnel_power);
    vec3 glass_color = mix(tint.rgb, vec3(0.82, 0.91, 1.0), fresnel * edge_reflection);
    ALBEDO = glass_color;
    ROUGHNESS = clamp(roughness + dust, 0.0, 1.0);
    METALLIC = 0.0;
    SPECULAR = 0.95;
    ALPHA = clamp(opacity + fresnel * 0.25, 0.02, 0.72);
}
