shader_type spatial;
render_mode cull_disabled;

uniform sampler2D frost_pattern : source_color;
uniform vec4 frost_tint : source_color = vec4(0.78, 0.88, 0.96, 1.0);
uniform float frost_coverage = 0.28;
uniform float frost_roughness = 0.42;
uniform float edge_frost = 0.35;

void fragment() {
    float pattern = texture(frost_pattern, UV * 2.0).r;
    float edge = 1.0 - smoothstep(0.0, 0.18, min(min(UV.x, 1.0-UV.x), min(UV.y, 1.0-UV.y)));
    float frost = clamp(pattern * frost_coverage + edge * edge_frost, 0.0, 1.0);
    ALBEDO = mix(vec3(0.035, 0.045, 0.055), frost_tint.rgb, frost);
    ROUGHNESS = mix(0.08, frost_roughness, frost);
    ALPHA = 1.0;
}
