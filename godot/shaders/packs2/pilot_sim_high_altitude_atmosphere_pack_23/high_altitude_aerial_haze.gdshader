shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, fog_disabled;

uniform vec3 haze_color : source_color = vec3(0.48, 0.66, 0.82);
uniform float haze_opacity = 0.16;
uniform float vertical_gradient = 0.65;
uniform float horizon_band = 0.28;

void fragment() {
    float horizon = pow(1.0 - clamp(UV.y, 0.0, 1.0), 2.0);
    float band = smoothstep(0.0, horizon_band, horizon);
    ALBEDO = haze_color;
    ALPHA = haze_opacity * band * vertical_gradient;
}
