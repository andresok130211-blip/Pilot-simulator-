shader_type spatial;
render_mode unshaded, blend_add, depth_draw_opaque, cull_back;

uniform vec3 blue_color : source_color = vec3(0.025, 0.18, 1.0);
uniform float intensity : hint_range(0.0, 30.0) = 5.5;
uniform float halo : hint_range(0.0, 2.0) = 0.5;
uniform float blink_amount : hint_range(0.0, 1.0) = 0.0;
uniform float blink_speed : hint_range(0.1, 10.0) = 1.5;

void fragment() {
    float r = length(UV - vec2(0.5));
    float core = 1.0 - smoothstep(0.06, 0.22, r);
    float aura = exp(-r * 10.0) * halo;
    float blink = mix(1.0, step(0.0, sin(TIME * blink_speed)), blink_amount);
    vec3 c = blue_color * intensity * (core + aura) * blink;
    ALBEDO = c;
    EMISSION = c;
    ALPHA = clamp(core + aura * 0.35, 0.0, 1.0);
}
