shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D rubber_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rubber_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tread_mask : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 rubber_tint : source_color = vec3(0.12, 0.115, 0.105);
uniform float tread_depth : hint_range(0.0, 1.0) = 0.8;
uniform float wear : hint_range(0.0, 1.0) = 0.22;
uniform float roughness : hint_range(0.0, 1.0) = 0.88;

void fragment() {
    float tread = texture(tread_mask, UV).r;
    vec3 base = texture(rubber_albedo, UV).rgb * rubber_tint;
    ALBEDO = base * mix(1.0, 0.76, tread * wear);
    NORMAL_MAP = texture(rubber_normal, UV).rgb;
    NORMAL_MAP_DEPTH = tread_depth;
    ROUGHNESS = mix(roughness, 0.72, wear);
    METALLIC = 0.0;
}
