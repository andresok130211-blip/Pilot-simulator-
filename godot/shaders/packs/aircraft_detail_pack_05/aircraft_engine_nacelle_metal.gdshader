shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D metal_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D metal_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D anisotropy_flow : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float metallic : hint_range(0.0, 1.0) = 0.92;
uniform float roughness : hint_range(0.0, 1.0) = 0.28;
uniform float anisotropy : hint_range(0.0, 1.0) = 0.72;
uniform float heat_discoloration : hint_range(0.0, 1.0) = 0.12;
uniform vec3 heat_tint : source_color = vec3(0.52, 0.34, 0.24);

void fragment() {
    vec3 base = texture(metal_albedo, UV).rgb;
    vec3 flow = texture(anisotropy_flow, UV).rgb;
    float heat = smoothstep(0.35, 0.9, UV.y) * heat_discoloration;
    ALBEDO = mix(base, base * heat_tint, heat);
    NORMAL_MAP = texture(metal_normal, UV).rgb;
    METALLIC = metallic;
    ROUGHNESS = roughness * texture(roughness_tex, UV).r;
    ANISOTROPY = anisotropy;
    ANISOTROPY_FLOW = flow.rg * 2.0 - 1.0;
}
