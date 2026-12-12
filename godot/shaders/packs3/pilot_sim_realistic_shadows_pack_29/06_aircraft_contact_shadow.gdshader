shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform vec4 shadow_color : source_color = vec4(0.015, 0.02, 0.028, 0.42);
uniform vec2 ellipse_scale = vec2(0.48, 0.28);
uniform float edge_softness : hint_range(0.01, 1.0) = 0.42;
uniform float opacity : hint_range(0.0, 1.0) = 0.55;
uniform float breakup : hint_range(0.0, 1.0) = 0.12;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform float noise_scale : hint_range(0.1, 20.0) = 3.0;

void fragment() {
    vec2 p = (UV - vec2(0.5)) * 2.0;
    p.x /= max(ellipse_scale.x, 0.001);
    p.y /= max(ellipse_scale.y, 0.001);
    float d = length(p);
    float mask = 1.0 - smoothstep(1.0 - edge_softness, 1.0, d);
    float n = texture(noise_texture, UV * noise_scale).r;
    mask *= mix(1.0, n, breakup);
    ALBEDO = shadow_color.rgb;
    ALPHA = mask * opacity * shadow_color.a;
}
