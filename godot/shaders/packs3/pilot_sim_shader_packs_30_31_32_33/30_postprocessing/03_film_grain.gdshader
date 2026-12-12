shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float grain_strength : hint_range(0.0, 0.12) = 0.018;
uniform float grain_scale : hint_range(100.0, 3000.0) = 900.0;
uniform float time_value = 0.0;
float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}
void fragment() {
    vec3 c = texture(screen_texture, SCREEN_UV).rgb;
    float n = hash21(floor(SCREEN_UV * grain_scale) + floor(time_value * 30.0)) - 0.5;
    COLOR = vec4(max(c + n * grain_strength, vec3(0.0)), 1.0);
}