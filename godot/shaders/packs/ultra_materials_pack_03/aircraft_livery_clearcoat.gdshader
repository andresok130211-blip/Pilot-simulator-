shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D livery_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D paint_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_mask : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 dirt_tint : source_color = vec3(0.42, 0.40, 0.36);
uniform float dirt_amount : hint_range(0.0, 1.0) = 0.08;
uniform float metallic : hint_range(0.0, 1.0) = 0.45;
uniform float roughness : hint_range(0.0, 1.0) = 0.24;
uniform float clearcoat : hint_range(0.0, 1.0) = 1.0;
uniform float clearcoat_roughness : hint_range(0.0, 1.0) = 0.08;

void fragment() {
    vec4 paint = texture(livery_tex, UV);
    float dirt = texture(dirt_mask, UV).r * dirt_amount;
    ALBEDO = mix(paint.rgb, paint.rgb * dirt_tint, dirt);
    NORMAL_MAP = texture(paint_normal, UV).rgb;
    METALLIC = metallic;
    ROUGHNESS = roughness;
    CLEARCOAT = clearcoat;
    CLEARCOAT_ROUGHNESS = clearcoat_roughness;
}
