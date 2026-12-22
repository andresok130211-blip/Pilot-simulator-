shader_type spatial;
render_mode unshaded;
uniform float pressure_factor : hint_range(0.0, 1.0) = 0.5;
uniform float contour_scale = 12.0;
uniform vec3 low_color : source_color = vec3(0.05, 0.25, 0.95);
uniform vec3 high_color : source_color = vec3(1.0, 0.12, 0.025);
void fragment() {
    float field = clamp(pressure_factor + 0.22 * sin(UV.x * contour_scale) * cos(UV.y * contour_scale), 0.0, 1.0);
    vec3 c = mix(low_color, high_color, field);
    ALBEDO = c;
    EMISSION = c * 0.22;
}