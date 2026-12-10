shader_type spatial;
uniform sampler2D window_mask : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 lit_color : source_color = vec3(1.0, 0.78, 0.48);
uniform vec3 unlit_color : source_color = vec3(0.055, 0.075, 0.09);
uniform float emission_energy : hint_range(0.0, 8.0) = 2.0;
uniform float lit_ratio : hint_range(0.0, 1.0) = 0.72;
void fragment() {
    float mask = step(1.0 - lit_ratio, texture(window_mask, UV).r);
    vec3 c = mix(unlit_color, lit_color, mask);
    ALBEDO = c;
    EMISSION = c * mask * emission_energy;
    ROUGHNESS = 0.28;
}