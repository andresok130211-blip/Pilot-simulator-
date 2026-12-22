shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D window_mask : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 warm_window_color : source_color = vec3(1.0, 0.63, 0.32);
uniform vec3 cool_window_color : source_color = vec3(0.48, 0.68, 1.0);
uniform float intensity : hint_range(0.0, 12.0) = 2.2;
uniform float cool_mix : hint_range(0.0, 1.0) = 0.15;

void fragment() {
    float mask = texture(window_mask, UV).r;
    float pattern = fract(sin(dot(floor(UV * 34.0), vec2(12.9898, 78.233))) * 43758.5453);
    float lit = step(0.38, pattern) * mask;
    vec3 color = mix(warm_window_color, cool_window_color, cool_mix);
    ALBEDO = color * lit * intensity;
    EMISSION = color * lit * intensity;
    ALPHA = lit;
}
