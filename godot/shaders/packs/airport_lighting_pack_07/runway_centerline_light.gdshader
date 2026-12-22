shader_type spatial;
render_mode unshaded, blend_add, depth_draw_opaque, cull_back;

uniform vec3 light_color : source_color = vec3(0.72, 0.88, 1.0);
uniform float intensity : hint_range(0.0, 40.0) = 8.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_speed : hint_range(0.1, 12.0) = 2.0;
uniform float lens_edge : hint_range(0.1, 1.0) = 0.72;

void fragment() {
    vec2 p = UV - vec2(0.5);
    float r = length(p);
    float lens = 1.0 - smoothstep(lens_edge * 0.5, lens_edge, r);
    float modulation = mix(1.0, 0.72 + 0.28 * sin(TIME * pulse_speed), pulse);
    vec3 glow = light_color * intensity * lens * modulation;
    ALBEDO = glow;
    EMISSION = glow;
    ALPHA = clamp(lens * 0.9, 0.0, 1.0);
}
