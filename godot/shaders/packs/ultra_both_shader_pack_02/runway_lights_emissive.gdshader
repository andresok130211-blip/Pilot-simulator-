shader_type spatial;
render_mode unshaded, cull_back;

uniform vec4 light_color : source_color = vec4(0.62, 0.86, 1.0, 1.0);
uniform float emission_energy : hint_range(0.0, 32.0) = 8.0;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.08;
uniform float pulse_speed = 2.0;
uniform float lens_core : hint_range(0.05, 0.8) = 0.28;
uniform float visibility : hint_range(0.0, 1.0) = 1.0;

void fragment() {
    vec2 p = UV - vec2(0.5);
    float r = length(p);
    float core = 1.0 - smoothstep(lens_core * 0.35, lens_core, r);
    float halo = exp(-r * 11.0) * 0.35;
    float pulse = 1.0 - pulse_amount + pulse_amount * (0.5 + 0.5 * sin(TIME * pulse_speed));
    float intensity = (core + halo) * pulse * visibility;
    ALBEDO = vec3(0.0);
    EMISSION = light_color.rgb * intensity * emission_energy;
    ALPHA = clamp(intensity, 0.0, 1.0);
}
