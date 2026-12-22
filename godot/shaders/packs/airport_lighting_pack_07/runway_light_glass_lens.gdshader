shader_type spatial;
render_mode unshaded, blend_add, depth_draw_opaque, cull_back;

uniform vec3 lens_color : source_color = vec3(1.0, 0.78, 0.48);
uniform float intensity : hint_range(0.0, 30.0) = 9.0;
uniform float fresnel_boost : hint_range(0.0, 2.0) = 0.5;
uniform float pulse_speed : hint_range(0.0, 8.0) = 0.0;

void fragment() {
    float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
    float lens = 1.0 - smoothstep(0.25, 0.5, length(UV - vec2(0.5)));
    float pulse = 1.0 + sin(TIME * pulse_speed) * 0.08;
    vec3 c = lens_color * intensity * lens * (1.0 + fresnel * fresnel_boost) * pulse;
    ALBEDO = c;
    EMISSION = c;
    ALPHA = lens;
}
