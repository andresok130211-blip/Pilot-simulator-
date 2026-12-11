shader_type spatial;
uniform sampler2D display_tex : source_color, repeat_disable, filter_linear_mipmap;
uniform float brightness : hint_range(0.0, 10.0) = 2.2;
uniform float contrast : hint_range(0.5, 2.0) = 1.0;
void fragment() {
    vec3 c = texture(display_tex, UV).rgb;
    c = max((c - vec3(0.5)) * contrast + vec3(0.5), vec3(0.0));
    ALBEDO = c;
    EMISSION = c * brightness;
    ROUGHNESS = 0.22;
}