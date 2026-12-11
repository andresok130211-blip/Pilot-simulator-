shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D coating_noise;
uniform vec4 coating_tint : source_color = vec4(0.12, 0.18, 0.2, 1.0);
uniform float coating_strength : hint_range(0.0, 1.0) = 0.16;
uniform float coating_roughness : hint_range(0.0, 1.0) = 0.19;
uniform float smudge_scale = 7.0;

void fragment() {
    float smudge = texture(coating_noise, UV * smudge_scale).r;
    ALBEDO = coating_tint.rgb * (0.65 + smudge * 0.35);
    ROUGHNESS = mix(0.08, coating_roughness, clamp(smudge * coating_strength + 0.08, 0.0, 1.0));
    METALLIC = 0.0;
    SPECULAR = 0.9;
}
