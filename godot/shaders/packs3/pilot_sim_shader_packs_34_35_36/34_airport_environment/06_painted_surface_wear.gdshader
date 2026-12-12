shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D paint_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D wear_mask : filter_linear_mipmap, repeat_enable;
uniform vec4 paint_tint : source_color = vec4(0.82, 0.84, 0.86, 1.0);
uniform vec3 exposed_base : source_color = vec3(0.28, 0.29, 0.3);
uniform float wear_strength : hint_range(0.0, 1.0) = 0.25;
void fragment() {
    vec2 uv = UV;
    float wear = texture(wear_mask, uv).r * wear_strength;
    vec3 paint = texture(paint_tex, uv).rgb * paint_tint.rgb;
    ALBEDO = mix(paint, exposed_base, wear);
    ROUGHNESS = mix(0.42, 0.86, wear);
    METALLIC = mix(0.18, 0.0, wear);
}