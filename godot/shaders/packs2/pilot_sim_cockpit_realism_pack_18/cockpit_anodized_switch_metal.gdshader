shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D brushed_normal : hint_normal;
uniform sampler2D engraving_mask;
uniform vec4 metal_color : source_color = vec4(0.32, 0.36, 0.38, 1.0);
uniform vec4 engraving_color : source_color = vec4(0.08, 0.09, 0.09, 1.0);
uniform float metallic_value : hint_range(0.0, 1.0) = 0.88;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.3;

void fragment() {
    float engraving = texture(engraving_mask, UV).r;
    ALBEDO = mix(metal_color.rgb, engraving_color.rgb, engraving);
    NORMAL_MAP = texture(brushed_normal, UV).rgb;
    ROUGHNESS = mix(roughness_value, 0.62, engraving);
    METALLIC = metallic_value;
}
