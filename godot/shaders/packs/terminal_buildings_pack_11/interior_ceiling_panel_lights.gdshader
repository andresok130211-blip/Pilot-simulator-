shader_type spatial;
uniform sampler2D panel_mask : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 panel_color : source_color = vec3(0.88, 0.94, 1.0);
uniform float emission_strength : hint_range(0.0, 12.0) = 3.5;
uniform float panel_intensity : hint_range(0.0, 1.0) = 0.9;
void fragment() {
    float mask = texture(panel_mask, UV).r * panel_intensity;
    ALBEDO = panel_color * mask;
    EMISSION = panel_color * mask * emission_strength;
    ROUGHNESS = 0.3;
}