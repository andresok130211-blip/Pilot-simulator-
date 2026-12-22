shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D fingerprint_mask;
uniform sampler2D surface_normal : hint_normal;
uniform vec4 base_tint : source_color = vec4(0.2, 0.24, 0.25, 1.0);
uniform float smudge_strength : hint_range(0.0, 1.0) = 0.3;
uniform float smudge_roughness : hint_range(0.0, 1.0) = 0.58;

void fragment() {
    float smudge = texture(fingerprint_mask, UV).r * smudge_strength;
    ALBEDO = base_tint.rgb * (1.0 - smudge * 0.12);
    NORMAL_MAP = texture(surface_normal, UV).rgb;
    ROUGHNESS = mix(0.28, smudge_roughness, smudge);
    METALLIC = 0.0;
    SPECULAR = 0.72;
}
