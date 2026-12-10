shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float exposure = 1.0;
uniform float contrast = 1.08;
uniform float saturation = 1.05;
uniform vec3 shadow_tint : source_color = vec3(0.92, 0.97, 1.02);
uniform vec3 highlight_tint : source_color = vec3(1.04, 0.98, 0.90);
uniform float warmth = 0.025;
void fragment() {
    vec3 c = textureLod(screen_texture, SCREEN_UV, 0.0).rgb * exposure;
    float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
    c = mix(vec3(l), c, saturation);
    c = (c - 0.5) * contrast + 0.5;
    float sh = 1.0 - smoothstep(0.05, 0.8, l);
    float hi = smoothstep(0.2, 1.4, l);
    c *= mix(vec3(1.0), shadow_tint, sh * 0.35);
    c *= mix(vec3(1.0), highlight_tint, hi * 0.35);
    c += vec3(warmth, warmth * 0.25, -warmth * 0.35);
    COLOR = vec4(max(c, vec3(0.0)), 1.0);
}