shader_type spatial;
render_mode unshaded, blend_add, depth_draw_opaque, cull_disabled;

uniform vec3 white_color : source_color = vec3(1.0, 0.94, 0.82);
uniform vec3 red_color : source_color = vec3(1.0, 0.025, 0.012);
uniform float intensity : hint_range(0.0, 30.0) = 7.0;
uniform float transition_angle : hint_range(-0.5, 0.5) = 0.0;
uniform float transition_softness : hint_range(0.001, 0.2) = 0.035;

void fragment() {
    float angle_metric = UV.y - 0.5 + transition_angle;
    float white_factor = smoothstep(-transition_softness, transition_softness, angle_metric);
    vec3 color = mix(red_color, white_color, white_factor);
    float lens = 1.0 - smoothstep(0.22, 0.5, length(UV - vec2(0.5)));
    ALBEDO = color * intensity * lens;
    EMISSION = color * intensity * lens;
    ALPHA = lens;
}
