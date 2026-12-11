shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D residue_mask;
uniform sampler2D surface_normal : hint_normal;
uniform vec4 residue_tint : source_color = vec4(0.35, 0.42, 0.3, 1.0);
uniform float residue_strength : hint_range(0.0, 1.0) = 0.28;
uniform float residue_roughness : hint_range(0.0, 1.0) = 0.52;

void fragment() {
    float residue = texture(residue_mask, UV).r * residue_strength;
    ALBEDO = mix(vec3(0.72, 0.75, 0.77), residue_tint.rgb, residue);
    NORMAL_MAP = texture(surface_normal, UV).rgb;
    ROUGHNESS = mix(0.3, residue_roughness, residue);
    METALLIC = 0.16 * (1.0 - residue);
}
