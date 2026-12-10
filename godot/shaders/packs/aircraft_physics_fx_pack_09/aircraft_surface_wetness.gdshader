shader_type spatial;
uniform sampler2D albedo_texture : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_texture : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D roughness_texture : repeat_enable, filter_linear_mipmap;
uniform float wetness : hint_range(0.0, 1.0) = 0.35;
uniform float wet_roughness : hint_range(0.02, 1.0) = 0.12;
uniform float rain_streak_scale = 18.0;
uniform float streak_speed = 0.7;
void fragment() {
    vec2 uv = UV;
    vec4 base = texture(albedo_texture, uv);
    float rough = texture(roughness_texture, uv).r;
    float streak = texture(roughness_texture, vec2(uv.x * rain_streak_scale, uv.y + TIME * streak_speed)).r;
    ALBEDO = base.rgb;
    NORMAL_MAP = texture(normal_texture, uv).rgb;
    ROUGHNESS = mix(rough, wet_roughness, wetness * smoothstep(0.35, 0.8, streak));
    METALLIC = 0.15;
}