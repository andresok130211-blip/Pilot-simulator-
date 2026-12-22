shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D paint_albedo : source_color, repeat_enable;
uniform sampler2D scratch_mask : hint_default_black, repeat_enable;
uniform sampler2D metal_albedo : source_color, repeat_enable;
uniform sampler2D paint_normal : hint_normal, repeat_enable;
uniform vec4 exposed_metal_tint : source_color = vec4(0.48, 0.49, 0.50, 1.0);
uniform float wear_strength : hint_range(0.0, 1.0) = 0.45;
uniform float uv_scale : hint_range(0.01, 60.0) = 1.0;

void fragment() {
    vec2 uv = UV * uv_scale;
    float wear = texture(scratch_mask, uv).r * wear_strength;
    vec3 metal = texture(metal_albedo, uv).rgb * exposed_metal_tint.rgb;
    ALBEDO = mix(texture(paint_albedo, uv).rgb, metal, wear);
    NORMAL_MAP = texture(paint_normal, uv).rgb;
    ROUGHNESS = mix(0.38, 0.62, wear);
    METALLIC = wear;
}
