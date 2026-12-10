shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled;

uniform vec3 beacon_color : source_color = vec3(1.0, 0.08, 0.025);
uniform float intensity : hint_range(0.0, 30.0) = 8.0;
uniform float pulse_speed : hint_range(0.1, 10.0) = 2.5;
uniform float pulse_width : hint_range(0.02, 0.5) = 0.12;
uniform float halo_strength : hint_range(0.0, 2.0) = 0.35;

void fragment() {
    float pulse = pow(max(0.0, sin(TIME * pulse_speed)), 8.0);
    float lens = smoothstep(0.5, 0.0, length(UV - vec2(0.5)));
    float halo = exp(-length(UV - vec2(0.5)) * 8.0) * halo_strength;
    float glow = (pulse * lens + halo * pulse) * intensity;
    ALBEDO = beacon_color * glow;
    EMISSION = beacon_color * glow;
    ALPHA = clamp(glow * pulse_width, 0.0, 1.0);
}
