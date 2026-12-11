shader_type spatial;
render_mode blend_add, cull_disabled, unshaded;

uniform vec4 heat_color : source_color = vec4(1.0, 0.19, 0.035, 1.0);
uniform float brake_temperature : hint_range(0.0, 1.0) = 0.0;
uniform float heat_intensity : hint_range(0.0, 8.0) = 2.0;
uniform float radial_falloff : hint_range(0.5, 8.0) = 2.4;
uniform float flicker_speed = 6.0;

void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    float r = length(p);
    float heat = (1.0 - smoothstep(0.0, 1.0, r));
    float flicker = 0.88 + 0.12 * sin(TIME * flicker_speed + UV.x * 13.0);
    float strength = pow(heat, radial_falloff) * brake_temperature * flicker;
    ALBEDO = heat_color.rgb * strength * heat_intensity;
    ALPHA = strength;
}
