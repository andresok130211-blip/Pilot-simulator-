shader_type spatial;
uniform sampler2D mask_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 light_color : source_color = vec3(0.18, 0.48, 0.72);
uniform float energy : hint_range(0.0, 8.0) = 1.3;
void fragment() {
    float mask = texture(mask_tex, UV).r;
    ALBEDO = light_color * mask;
    EMISSION = light_color * mask * energy;
    ROUGHNESS = 0.5;
}