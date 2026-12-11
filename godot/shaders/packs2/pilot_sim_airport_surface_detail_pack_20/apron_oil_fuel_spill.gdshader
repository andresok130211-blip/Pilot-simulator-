shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D spill_mask;
uniform sampler2D spill_noise;
uniform vec4 stain_color : source_color = vec4(0.12, 0.105, 0.082, 1.0);
uniform float stain_strength : hint_range(0.0, 1.0) = 0.48;
uniform float stain_gloss : hint_range(0.0, 1.0) = 0.32;
uniform float breakup_scale = 9.0;

void fragment() {
    float mask = texture(spill_mask, UV).r;
    float breakup = texture(spill_noise, UV * breakup_scale).r;
    float stain = clamp(mask * (0.65 + breakup * 0.7) * stain_strength, 0.0, 1.0);
    vec3 base = vec3(0.43, 0.44, 0.42);
    ALBEDO = mix(base, stain_color.rgb, stain);
    ROUGHNESS = mix(0.88, stain_gloss, stain);
    METALLIC = 0.04 * stain;
}
