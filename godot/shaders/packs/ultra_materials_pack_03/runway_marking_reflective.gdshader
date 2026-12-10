shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D marking_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D marking_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 paint_color : source_color = vec3(0.92, 0.92, 0.86);
uniform float roughness : hint_range(0.0, 1.0) = 0.48;
uniform float metallic : hint_range(0.0, 1.0) = 0.05;
uniform float retroreflective_boost : hint_range(0.0, 2.0) = 0.25;

void fragment() {
    vec4 tex = texture(marking_tex, UV);
    float coverage = tex.a;
    ALBEDO = mix(vec3(0.0), tex.rgb * paint_color, coverage);
    NORMAL_MAP = texture(marking_normal, UV).rgb;
    ROUGHNESS = roughness;
    METALLIC = metallic;
    EMISSION = tex.rgb * coverage * retroreflective_boost * 0.08;
}
