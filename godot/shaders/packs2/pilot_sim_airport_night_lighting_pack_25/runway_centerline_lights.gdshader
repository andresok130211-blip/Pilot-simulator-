shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 center_color : source_color = vec4(0.95, 0.97, 1.0, 1.0);
uniform float emission_energy : hint_range(0.0, 40.0) = 10.0;
uniform float intensity_variation : hint_range(0.0, 1.0) = 0.12;
uniform float variation_scale : hint_range(0.1, 100.0) = 8.0;

void fragment() {
    float variation = 1.0 - intensity_variation * (0.5 + 0.5 * sin(UV.x * variation_scale));
    ALBEDO = center_color.rgb;
    EMISSION = center_color.rgb * emission_energy * variation;
    ALPHA = center_color.a;
}
