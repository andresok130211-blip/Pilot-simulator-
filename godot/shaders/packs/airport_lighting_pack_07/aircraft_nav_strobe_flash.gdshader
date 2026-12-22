shader_type spatial;
render_mode unshaded, blend_add, depth_draw_opaque, cull_disabled;

uniform vec3 strobe_color : source_color = vec3(1.0, 1.0, 0.92);
uniform float intensity : hint_range(0.0, 60.0) = 24.0;
uniform float flash_rate : hint_range(0.2, 5.0) = 1.2;
uniform float flash_duration : hint_range(0.01, 0.25) = 0.055;
uniform float halo_strength : hint_range(0.0, 2.0) = 0.55;

void fragment() {
    float phase = fract(TIME * flash_rate);
    float flash = 1.0 - smoothstep(flash_duration * 0.45, flash_duration, phase);
    float r = length(UV - vec2(0.5));
    float core = 1.0 - smoothstep(0.08, 0.24, r);
    float halo = exp(-r * 12.0) * halo_strength;
    vec3 c = strobe_color * intensity * flash * (core + halo);
    ALBEDO = c;
    EMISSION = c;
    ALPHA = clamp(flash * (core + halo) * 0.6, 0.0, 1.0);
}
