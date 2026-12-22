shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D residue_mask;
uniform sampler2D concrete_albedo : source_color;
uniform sampler2D concrete_normal : hint_normal;
uniform vec4 fluid_residue_color : source_color = vec4(0.34, 0.39, 0.27, 1.0);
uniform float residue_strength : hint_range(0.0, 1.0) = 0.38;
uniform float residue_roughness : hint_range(0.0, 1.0) = 0.46;

void fragment() {
    float mask = texture(residue_mask, UV).r * residue_strength;
    ALBEDO = mix(texture(concrete_albedo, UV).rgb, fluid_residue_color.rgb, mask);
    NORMAL_MAP = texture(concrete_normal, UV).rgb;
    ROUGHNESS = mix(0.88, residue_roughness, mask);
    METALLIC = 0.0;
}
