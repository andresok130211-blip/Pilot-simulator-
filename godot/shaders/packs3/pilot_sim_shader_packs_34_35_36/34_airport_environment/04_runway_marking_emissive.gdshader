shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D marking_mask : filter_linear_mipmap, repeat_enable;
uniform vec4 paint_color : source_color = vec4(0.92, 0.91, 0.84, 1.0);
uniform vec4 emission_color : source_color = vec4(0.8, 0.82, 0.75, 1.0);
uniform float glow : hint_range(0.0, 4.0) = 0.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.88;
void fragment() {
    float m = texture(marking_mask, UV).r;
    ALBEDO = paint_color.rgb * m;
    EMISSION = emission_color.rgb * m * glow;
    ROUGHNESS = roughness;
}