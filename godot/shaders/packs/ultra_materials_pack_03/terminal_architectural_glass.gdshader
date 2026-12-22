shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D tint_mask : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 glass_tint : source_color = vec3(0.28, 0.43, 0.52);
uniform float tint_strength : hint_range(0.0, 1.0) = 0.35;
uniform float roughness : hint_range(0.0, 1.0) = 0.08;
uniform float metallic : hint_range(0.0, 1.0) = 0.18;
uniform float opacity : hint_range(0.0, 1.0) = 0.88;
uniform float emission_strength : hint_range(0.0, 2.0) = 0.0;

void fragment() {
    vec3 mask_color = texture(tint_mask, UV).rgb;
    ALBEDO = mix(vec3(0.72, 0.82, 0.88), glass_tint * mask_color, tint_strength);
    METALLIC = metallic;
    ROUGHNESS = roughness;
    ALPHA = opacity;
    EMISSION = glass_tint * emission_strength;
}
