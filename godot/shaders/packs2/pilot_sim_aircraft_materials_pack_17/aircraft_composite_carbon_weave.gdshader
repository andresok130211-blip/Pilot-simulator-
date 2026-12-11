shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D weave_texture;
uniform sampler2D weave_normal : hint_normal;
uniform vec4 composite_tint : source_color = vec4(0.12, 0.14, 0.16, 1.0);
uniform float weave_scale = 42.0;
uniform float resin_gloss : hint_range(0.0, 1.0) = 0.72;
uniform float weave_strength : hint_range(0.0, 1.0) = 0.55;

void fragment() {
    vec2 uv = UV * weave_scale;
    float weave = texture(weave_texture, uv).r;
    vec3 pattern_color = mix(composite_tint.rgb * 0.72, composite_tint.rgb * 1.22, weave);
    ALBEDO = mix(composite_tint.rgb, pattern_color, weave_strength);
    NORMAL_MAP = texture(weave_normal, uv).rgb;
    ROUGHNESS = mix(0.42, 0.16, resin_gloss);
    METALLIC = 0.12;
    SPECULAR = 0.8;
}
