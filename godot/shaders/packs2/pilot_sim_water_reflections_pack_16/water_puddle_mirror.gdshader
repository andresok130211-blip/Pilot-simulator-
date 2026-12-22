shader_type spatial;
render_mode blend_mix, cull_back;

uniform sampler2D puddle_mask;
uniform sampler2D ripple_normal : hint_normal, repeat_enable;
uniform vec4 puddle_tint : source_color = vec4(0.035, 0.07, 0.085, 1.0);
uniform float puddle_coverage : hint_range(0.0, 1.0) = 0.8;
uniform float ripple_tiling = 7.0;
uniform float ripple_speed = 0.025;
uniform float puddle_roughness : hint_range(0.0, 1.0) = 0.08;

void fragment() {
    float mask = texture(puddle_mask, UV).r * puddle_coverage;
    vec2 flow = UV * ripple_tiling + vec2(TIME * ripple_speed, -TIME * ripple_speed * 0.7);
    NORMAL_MAP = texture(ripple_normal, flow).rgb;
    ALBEDO = puddle_tint.rgb;
    ROUGHNESS = mix(0.82, puddle_roughness, mask);
    METALLIC = mask * 0.18;
    SPECULAR = mix(0.25, 0.9, mask);
}
