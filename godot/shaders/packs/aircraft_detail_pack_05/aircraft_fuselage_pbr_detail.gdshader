shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D paint_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D paint_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D paint_orm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D grime_mask : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 grime_color : source_color = vec3(0.34, 0.32, 0.29);
uniform float grime_strength : hint_range(0.0, 1.0) = 0.12;
uniform float normal_depth : hint_range(0.0, 2.0) = 1.0;
uniform float metallic : hint_range(0.0, 1.0) = 0.32;
uniform float clearcoat : hint_range(0.0, 1.0) = 0.9;
uniform float clearcoat_roughness : hint_range(0.0, 1.0) = 0.12;

void fragment() {
    vec4 paint = texture(paint_albedo, UV);
    float grime = texture(grime_mask, UV).r * grime_strength;
    vec3 n = texture(paint_normal, UV).rgb;
    n.xy = (n.xy - 0.5) * normal_depth + 0.5;
    vec3 orm = texture(paint_orm, UV).rgb;

    ALBEDO = mix(paint.rgb, paint.rgb * grime_color, grime);
    NORMAL_MAP = n;
    METALLIC = metallic * orm.b;
    ROUGHNESS = clamp(orm.g, 0.08, 1.0);
    AO = mix(1.0, orm.r, 0.7);
    CLEARCOAT = clearcoat;
    CLEARCOAT_ROUGHNESS = clearcoat_roughness;
}
