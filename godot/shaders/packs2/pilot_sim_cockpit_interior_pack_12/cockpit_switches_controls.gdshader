shader_type spatial;
uniform sampler2D controls_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec3 indicator_color : source_color = vec3(0.9, 0.24, 0.08);
uniform float indicator_energy : hint_range(0.0, 5.0) = 0.35;
void fragment() {
    vec4 c = texture(controls_tex, UV);
    ALBEDO = c.rgb * vec3(0.19, 0.20, 0.19);
    NORMAL_MAP = texture(normal_tex, UV).rgb;
    EMISSION = indicator_color * c.a * indicator_energy;
    ROUGHNESS = 0.48;
    METALLIC = 0.42;
}