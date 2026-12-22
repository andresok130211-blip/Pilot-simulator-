shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
uniform sampler2D dirt_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 dirt_tint : source_color = vec4(0.45, 0.42, 0.34, 0.22);
uniform float dirt_strength : hint_range(0.0, 1.0) = 0.18;
uniform float uv_scale = 1.0;
void fragment() {
    vec4 d = texture(dirt_texture, UV * uv_scale) * dirt_tint;
    ALBEDO = d.rgb;
    ROUGHNESS = 0.65;
    ALPHA = d.a * dirt_strength;
}