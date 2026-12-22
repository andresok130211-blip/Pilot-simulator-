shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform float roughness = 0.88;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.22;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform vec3 wet_tint : source_color = vec3(0.34, 0.39, 0.43);
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float puddle_roughness : hint_range(0.0, 1.0) = 0.12;

void fragment() {
    vec2 uv = UV * uv_scale;
    vec4 base = texture(albedo_tex, uv);
    vec3 detail = texture(detail_tex, uv * 5.0).rgb;
    vec3 color = base.rgb * mix(vec3(1.0), detail * 1.6, detail_strength);
    vec3 n = texture(normal_tex, uv).rgb * 2.0 - 1.0;
    n.xy *= normal_strength;
    ALBEDO = mix(color, color * wet_tint, wetness * 0.55);
    NORMAL_MAP = normalize(n) * 0.5 + 0.5;
    float r = texture(roughness_tex, uv).r * roughness;
    ROUGHNESS = mix(r, puddle_roughness, wetness);
    METALLIC = 0.0;
}
