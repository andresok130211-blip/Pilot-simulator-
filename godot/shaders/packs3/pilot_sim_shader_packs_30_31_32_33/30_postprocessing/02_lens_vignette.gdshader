shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength : hint_range(0.0, 1.0) = 0.22;
uniform float radius : hint_range(0.2, 1.2) = 0.78;
uniform float softness : hint_range(0.05, 1.0) = 0.55;
void fragment() {
    vec2 p = (SCREEN_UV - 0.5) * vec2(1.0, 1.0);
    float d = length(p);
    float v = 1.0 - smoothstep(radius - softness, radius, d);
    vec3 c = texture(screen_texture, SCREEN_UV).rgb;
    COLOR = vec4(c * mix(1.0 - strength, 1.0, v), 1.0);
}