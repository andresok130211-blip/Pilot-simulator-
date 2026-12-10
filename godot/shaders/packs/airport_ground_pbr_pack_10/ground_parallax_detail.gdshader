shader_type spatial;
uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D height_tex : repeat_enable, filter_linear_mipmap;
uniform float height_scale : hint_range(0.0, 0.12) = 0.035;
uniform int layers : hint_range(4, 24) = 12;
void fragment() {
    vec2 uv = UV;
    vec3 view_dir = normalize(TANGENT * VIEW.x + BINORMAL * VIEW.y + NORMAL * VIEW.z);
    float layer_depth = 1.0 / float(layers);
    vec2 delta = view_dir.xy * height_scale / max(view_dir.z, 0.15) / float(layers);
    float depth = 0.0;
    float h = texture(height_tex, uv).r;
    for (int i = 0; i < 24; i++) {
        if (i >= layers || depth >= h) { break; }
        uv -= delta;
        depth += layer_depth;
        h = texture(height_tex, uv).r;
    }
    ALBEDO = texture(albedo_tex, uv).rgb;
    NORMAL_MAP = texture(normal_tex, uv).rgb;
    ROUGHNESS = 0.86;
}