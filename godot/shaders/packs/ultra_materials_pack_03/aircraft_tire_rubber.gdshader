shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D rubber_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rubber_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D wear_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 rubber_tint : source_color = vec3(0.12, 0.12, 0.115);
uniform float wear_amount : hint_range(0.0, 1.0) = 0.25;
uniform float roughness : hint_range(0.0, 1.0) = 0.86;

void fragment() {
    vec2 uv = UV;
    float wear = texture(wear_tex, uv).r * wear_amount;
    vec3 rubber = texture(rubber_tex, uv).rgb * rubber_tint;
    ALBEDO = mix(rubber, rubber * 1.45, wear);
    NORMAL_MAP = texture(rubber_normal, uv).rgb;
    ROUGHNESS = mix(roughness, 0.68, wear);
    METALLIC = 0.0;
}
