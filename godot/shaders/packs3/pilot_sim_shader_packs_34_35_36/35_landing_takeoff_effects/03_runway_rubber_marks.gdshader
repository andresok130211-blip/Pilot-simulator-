shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D rubber_mask : filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform float uv_scale = 5.0;
uniform float mark_strength : hint_range(0.0, 1.0) = 0.65;
uniform vec3 rubber_color : source_color = vec3(0.055, 0.058, 0.06);
void fragment() {
    vec2 uv = UV * uv_scale;
    float m = texture(rubber_mask, uv).r * mark_strength;
    vec3 asphalt = texture(asphalt_albedo, uv).rgb;
    ALBEDO = mix(asphalt, rubber_color, m);
    ROUGHNESS = mix(0.88, 0.96, m);
    METALLIC = 0.0;
}