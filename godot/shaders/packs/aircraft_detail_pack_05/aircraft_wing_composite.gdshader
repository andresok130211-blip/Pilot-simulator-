shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D composite_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D composite_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D composite_orm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D leading_edge_wear : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 exposed_metal : source_color = vec3(0.42, 0.44, 0.46);
uniform float wear_amount : hint_range(0.0, 1.0) = 0.18;
uniform float metallic_boost : hint_range(0.0, 1.0) = 0.65;

void fragment() {
    vec3 base = texture(composite_albedo, UV).rgb;
    vec3 normal = texture(composite_normal, UV).rgb;
    vec3 orm = texture(composite_orm, UV).rgb;
    float wear = texture(leading_edge_wear, UV).r * wear_amount;
    ALBEDO = mix(base, exposed_metal, wear);
    NORMAL_MAP = normal;
    METALLIC = mix(orm.b, 0.82, wear * metallic_boost);
    ROUGHNESS = mix(orm.g, 0.34, wear);
    AO = orm.r;
}
