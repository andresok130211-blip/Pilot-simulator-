shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec4 nav_color : source_color = vec4(1.0, 0.03, 0.015, 1.0);
uniform float energy : hint_range(0.0, 40.0) = 14.0;
uniform float blink_rate = 1.0;
uniform float blink_duty : hint_range(0.05, 0.95) = 0.5;
uniform float glow_radius : hint_range(0.05, 0.8) = 0.35;

void fragment() {
    vec2 p = UV - vec2(0.5);
    float r = length(p);
    float core = 1.0 - smoothstep(glow_radius * 0.35, glow_radius, r);
    float halo = exp(-r * 10.0) * 0.4;
    float phase = fract(TIME * blink_rate);
    float blink = step(1.0 - blink_duty, phase);
    float intensity = (core + halo) * blink;
    ALBEDO = vec3(0.0);
    EMISSION = nav_color.rgb * intensity * energy;
    ALPHA = clamp(intensity, 0.0, 1.0);
}
