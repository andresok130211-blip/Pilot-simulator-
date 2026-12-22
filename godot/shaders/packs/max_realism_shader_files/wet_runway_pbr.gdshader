shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

uniform vec4 asphalt_tint : source_color = vec4(0.12, 0.13, 0.145, 1.0);
uniform sampler2D asphalt_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_textures = false;
uniform float wetness : hint_range(0.0, 1.0) = 0.72;
uniform float puddle_scale : hint_range(1.0, 80.0) = 24.0;
uniform float puddle_amount : hint_range(0.0, 1.0) = 0.32;
uniform float dry_roughness : hint_range(0.3, 1.0) = 0.88;
uniform float wet_roughness : hint_range(0.02, 0.45) = 0.11;
uniform float tire_marks : hint_range(0.0, 1.0) = 0.22;

float hash21(vec2 p) {
    p = fract(p * vec2(127.1, 311.7));
    p += dot(p, p + 19.19);
    return fract(p.x * p.y);
}
float noise2(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2(1.0,0.0)), f.x),
               mix(hash21(i + vec2(0.0,1.0)), hash21(i + vec2(1.0,1.0)), f.x), f.y);
}
void fragment() {
    vec3 base = asphalt_tint.rgb;
    if (use_textures) base *= texture(asphalt_tex, UV * 8.0).rgb;

    float n = noise2(UV * puddle_scale);
    float puddle = smoothstep(0.48, 0.78, n) * puddle_amount * wetness;
    float grain = noise2(UV * 420.0);
    float tire = exp(-pow((UV.y - 0.48) * 18.0, 2.0)) * (0.55 + 0.45 * noise2(UV * 35.0));
    base *= 0.88 + grain * 0.16;
    base *= 1.0 - tire * tire_marks * 0.35;
    base *= 1.0 - puddle * 0.18;

    if (use_textures) {
        NORMAL_MAP = texture(normal_tex, UV * 8.0).rgb;
        NORMAL_MAP_DEPTH = 0.35;
    }

    ALBEDO = base;
    ROUGHNESS = mix(dry_roughness, wet_roughness, clamp(wetness * (0.45 + puddle), 0.0, 1.0));
    METALLIC = 0.02;
    SPECULAR = mix(0.25, 0.9, wetness);
}
