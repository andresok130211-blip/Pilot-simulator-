shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 blur_vector = vec2(0.0, 0.0);
/* Feed blur_vector from camera motion in screen UV per frame. Keep it very small. */
uniform float intensity : hint_range(0.0, 2.0) = 0.7;
uniform int samples : hint_range(3, 12) = 7;
void fragment() {
    vec2 delta = blur_vector * intensity;
    vec4 sum = vec4(0.0);
    float count = 0.0;
    for (int i = 0; i < 12; i++) {
        if (i >= samples) { break; }
        float t = float(i) / max(float(samples - 1), 1.0) - 0.5;
        vec2 uv = clamp(SCREEN_UV + delta * t, vec2(0.001), vec2(0.999));
        sum += textureLod(screen_texture, uv, 0.0);
        count += 1.0;
    }
    COLOR = sum / max(count, 1.0);
}