shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D metal_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D metal_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D micro_roughness : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec2 uv_scale = vec2(1.0);
uniform float metallic : hint_range(0.0, 1.0) = 0.82;
uniform float roughness : hint_range(0.0, 1.0) = 0.38;
uniform float brushing_strength : hint_range(0.0, 2.0) = 1.0;

void fragment() {
    vec2 uv = UV * uv_scale;
    ALBEDO = texture(metal_albedo, uv).rgb;
    vec3 n = texture(metal_normal, uv).rgb * 2.0 - 1.0;
    n.xy *= brushing_strength;
    NORMAL_MAP = normalize(n) * 0.5 + 0.5;
    METALLIC = metallic;
    ROUGHNESS = roughness * texture(micro_roughness, uv * vec2(1.0, 8.0)).r;
}
