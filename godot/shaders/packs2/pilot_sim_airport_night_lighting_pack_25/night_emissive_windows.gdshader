shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D window_mask : source_color, filter_linear, repeat_enable;
uniform vec4 window_color : source_color = vec4(1.0, 0.72, 0.38, 1.0);
uniform float emission_energy : hint_range(0.0, 20.0) = 2.5;
uniform float random_variation : hint_range(0.0, 1.0) = 0.35;
uniform float variation_scale : hint_range(0.1, 100.0) = 17.0;

void fragment() {
    float mask = texture(window_mask, UV).r;
    float pattern = 1.0 - random_variation * (0.5 + 0.5 * sin(UV.x * variation_scale + UV.y * 31.7));
    float lit = mask * pattern;
    ALBEDO = window_color.rgb * lit;
    EMISSION = window_color.rgb * emission_energy * lit;
}
