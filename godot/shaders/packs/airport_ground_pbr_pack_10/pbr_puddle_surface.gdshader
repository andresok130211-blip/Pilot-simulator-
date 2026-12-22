shader_type spatial;
uniform sampler2D puddle_mask : repeat_enable, filter_linear_mipmap;
uniform sampler2D ripple_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec3 water_tint : source_color = vec3(0.22, 0.28, 0.31);
uniform float puddle_coverage : hint_range(0.0, 1.0) = 0.45;
uniform float ripple_speed = 0.12;
uniform float ripple_scale = 1.0;
void fragment() {
    float mask = texture(puddle_mask, UV).r * puddle_coverage;
    vec2 uv = UV * ripple_scale + vec2(TIME * ripple_speed, TIME * ripple_speed * 0.6);
    ALBEDO = water_tint;
    NORMAL_MAP = texture(ripple_normal, uv).rgb;
    ROUGHNESS = mix(0.82, 0.08, mask);
    METALLIC = 0.08 * mask;
}