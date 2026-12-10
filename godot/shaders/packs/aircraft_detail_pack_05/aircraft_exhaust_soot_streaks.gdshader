shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D paint_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D soot_mask : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 soot_color : source_color = vec3(0.12, 0.115, 0.105);
uniform float soot_strength : hint_range(0.0, 1.0) = 0.32;
uniform float soot_roughness : hint_range(0.0, 1.0) = 0.92;

void fragment() {
    vec3 paint = texture(paint_tex, UV).rgb;
    float soot = texture(soot_mask, UV).r * soot_strength;
    ALBEDO = mix(paint, soot_color, soot);
    NORMAL_MAP = texture(normal_tex, UV).rgb;
    ROUGHNESS = mix(0.28, soot_roughness, soot);
    METALLIC = mix(0.35, 0.02, soot);
}
