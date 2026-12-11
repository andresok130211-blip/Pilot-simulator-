shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D plastic_albedo : source_color;
uniform sampler2D plastic_normal : hint_normal;
uniform sampler2D wear_mask;
uniform vec4 plastic_tint : source_color = vec4(0.095, 0.12, 0.13, 1.0);
uniform vec4 worn_tint : source_color = vec4(0.19, 0.2, 0.19, 1.0);
uniform float wear_strength : hint_range(0.0, 1.0) = 0.35;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.72;

void fragment() {
    float wear = texture(wear_mask, UV).r * wear_strength;
    vec3 base = texture(plastic_albedo, UV).rgb * plastic_tint.rgb;
    ALBEDO = mix(base, worn_tint.rgb, wear);
    NORMAL_MAP = texture(plastic_normal, UV).rgb;
    ROUGHNESS = mix(roughness_value, 0.48, wear);
    METALLIC = 0.0;
}
