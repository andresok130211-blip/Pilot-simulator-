shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float exposure : hint_range(0.5, 2.0) = 1.0;
uniform float contrast : hint_range(0.5, 1.5) = 1.04;
uniform float saturation : hint_range(0.0, 2.0) = 1.04;
uniform vec3 shadow_tint : source_color = vec3(0.96, 0.985, 1.0);
uniform vec3 highlight_tint : source_color = vec3(1.0, 0.97, 0.92);
void fragment() {
    vec3 c = texture(screen_texture, SCREEN_UV).rgb * exposure;
    c = (c - 0.5) * contrast + 0.5;
    float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
    c = mix(vec3(l), c, saturation);
    float sh = 1.0 - smoothstep(0.0, 0.75, l);
    float hi = smoothstep(0.25, 1.0, l);
    c *= mix(vec3(1.0), shadow_tint, sh * 0.25);
    c *= mix(vec3(1.0), highlight_tint, hi * 0.22);
    COLOR = vec4(c, 1.0);
}