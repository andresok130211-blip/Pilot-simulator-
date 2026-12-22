shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

uniform vec4 paint_color : source_color = vec4(0.82, 0.86, 0.90, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_albedo_tex = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_normal_tex = false;
uniform sampler2D roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool use_roughness_tex = false;
uniform float metallic : hint_range(0.0, 1.0) = 0.32;
uniform float roughness : hint_range(0.03, 1.0) = 0.24;
uniform float clearcoat : hint_range(0.0, 1.0) = 0.7;
uniform float clearcoat_roughness : hint_range(0.02, 0.5) = 0.09;
uniform float micro_wear : hint_range(0.0, 0.25) = 0.035;
uniform float dirt_amount : hint_range(0.0, 1.0) = 0.08;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}
void fragment() {
    vec4 texel = use_albedo_tex ? texture(albedo_tex, UV) : vec4(1.0);
    float grain = hash21(UV * 1800.0);
    float wear = mix(1.0 - micro_wear, 1.0, grain);
    vec3 paint = paint_color.rgb * texel.rgb * wear;
    paint = mix(paint, paint * vec3(0.72, 0.69, 0.62), dirt_amount * smoothstep(0.15, 0.95, UV.y));

    if (use_normal_tex) {
        NORMAL_MAP = texture(normal_tex, UV).rgb;
        NORMAL_MAP_DEPTH = 0.65;
    }

    float r = roughness;
    if (use_roughness_tex) {
        r *= texture(roughness_tex, UV).r;
    }
    r = clamp(r + (grain - 0.5) * micro_wear, 0.035, 1.0);

    ALBEDO = paint;
    METALLIC = metallic;
    ROUGHNESS = r;
    SPECULAR = 0.62;
    CLEARCOAT = clearcoat;
    CLEARCOAT_GLOSS = 1.0 - clearcoat_roughness;
}
