shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D reflection_mask : filter_linear, repeat_enable;
uniform vec4 glass_tint : source_color = vec4(0.72, 0.86, 0.92, 0.16);
uniform float reflection_strength : hint_range(0.0, 1.0) = 0.22;
uniform float tint_strength : hint_range(0.0, 1.0) = 0.12;
void fragment() {
    vec3 scene = texture(screen_texture, SCREEN_UV).rgb;
    float mask = texture(reflection_mask, UV).r;
    vec3 reflected = mix(scene, vec3(0.72, 0.82, 0.9), mask * reflection_strength);
    ALBEDO = mix(reflected, glass_tint.rgb, tint_strength);
    ROUGHNESS = 0.08;
    METALLIC = 0.0;
    ALPHA = glass_tint.a;
}