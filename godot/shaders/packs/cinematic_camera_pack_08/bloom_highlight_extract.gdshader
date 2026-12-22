shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float threshold : hint_range(0.0, 4.0) = 1.15;
uniform float knee : hint_range(0.01, 1.0) = 0.35;
uniform float intensity : hint_range(0.0, 3.0) = 1.0;
void fragment() {
    vec3 c = textureLod(screen_texture, SCREEN_UV, 0.0).rgb;
    float brightness = max(max(c.r, c.g), c.b);
    float soft = clamp((brightness - threshold + knee) / (2.0 * knee), 0.0, 1.0);
    soft = soft * soft * knee;
    float contribution = max(brightness - threshold, soft) / max(brightness, 0.0001);
    COLOR = vec4(c * contribution * intensity, 1.0);
}