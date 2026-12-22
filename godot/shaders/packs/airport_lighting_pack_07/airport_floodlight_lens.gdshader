shader_type spatial;
render_mode unshaded, blend_add, depth_draw_opaque, cull_disabled;

uniform sampler2D lens_mask : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform vec3 lamp_color : source_color = vec3(1.0, 0.82, 0.62);
uniform float intensity : hint_range(0.0, 50.0) = 12.0;
uniform float hotspot : hint_range(0.0, 1.0) = 0.65;
uniform float flicker : hint_range(0.0, 0.08) = 0.0;

void fragment() {
    vec2 p = UV - vec2(0.5);
    float radial = exp(-dot(p, p) * 24.0);
    float mask = texture(lens_mask, UV).r;
    float noise = 1.0 + sin(TIME * 83.0) * flicker;
    float glow = mix(radial, mask, hotspot) * intensity * noise;
    vec3 c = lamp_color * glow;
    ALBEDO = c;
    EMISSION = c;
    ALPHA = clamp(glow * 0.18, 0.0, 1.0);
}
