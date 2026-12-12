shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 paint_color : source_color = vec4(0.82, 0.84, 0.86, 1.0);
uniform sampler2D paint_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_paint_texture = false;
uniform bool use_normal_texture = false;
uniform float roughness : hint_range(0.02, 1.0) = 0.34;
uniform float metallic : hint_range(0.0, 1.0) = 0.18;
uniform float micro_detail_strength : hint_range(0.0, 1.0) = 0.12;

void fragment() {
    vec4 paint = use_paint_texture ? texture(paint_texture, UV) : vec4(1.0);
    ALBEDO = paint_color.rgb * paint.rgb;
    ALPHA = paint_color.a * paint.a;
    if (use_normal_texture) {
        NORMAL_MAP = texture(normal_texture, UV).rgb;
    }
    ROUGHNESS = clamp(roughness + (1.0 - texture(paint_texture, UV).r) * micro_detail_strength * float(use_paint_texture), 0.02, 1.0);
    METALLIC = metallic;
}
