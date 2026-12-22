shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D concrete_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D stains_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cracks_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec2 uv_scale = vec2(1.0);
uniform float stain_strength : hint_range(0.0, 1.0) = 0.35;
uniform float crack_strength : hint_range(0.0, 1.0) = 0.3;
uniform float roughness : hint_range(0.0, 1.0) = 0.92;

void fragment() {
    vec2 uv = UV * uv_scale;
    vec3 base = texture(concrete_tex, uv).rgb;
    vec3 stains = texture(stains_tex, uv * 1.7).rgb;
    float cracks = texture(cracks_tex, uv * 2.3).r;
    vec3 color = mix(base, base * stains, stain_strength);
    color *= 1.0 - cracks * crack_strength * 0.45;
    ALBEDO = color;
    NORMAL_MAP = texture(normal_tex, uv).rgb;
    ROUGHNESS = roughness;
    METALLIC = 0.0;
}
