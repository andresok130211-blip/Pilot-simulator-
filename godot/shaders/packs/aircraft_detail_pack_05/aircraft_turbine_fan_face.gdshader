shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D fan_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D fan_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float rotor_speed : hint_range(-80.0, 80.0) = 18.0;
uniform float rotation_amount : hint_range(0.0, 1.0) = 1.0;
uniform float metallic : hint_range(0.0, 1.0) = 0.88;
uniform float roughness : hint_range(0.0, 1.0) = 0.24;

void fragment() {
    vec2 centered = UV - vec2(0.5);
    float angle = TIME * rotor_speed * rotation_amount;
    float c = cos(angle);
    float s = sin(angle);
    vec2 rotated_uv = mat2(vec2(c, -s), vec2(s, c)) * centered + vec2(0.5);
    vec3 base = texture(fan_albedo, rotated_uv).rgb;
    ALBEDO = base;
    NORMAL_MAP = texture(fan_normal, rotated_uv).rgb;
    METALLIC = metallic;
    ROUGHNESS = roughness;
}
