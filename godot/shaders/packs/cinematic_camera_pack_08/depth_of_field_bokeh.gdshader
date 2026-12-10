shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform float focus_distance = 80.0;
uniform float focus_range = 45.0;
uniform float max_blur_lod : hint_range(0.0, 5.0) = 2.0;
void vertex() {
    POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}
void fragment() {
    float raw_depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
    vec4 view_pos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
    float linear_depth = abs(view_pos.z / max(view_pos.w, 0.00001));
    float coc = clamp(abs(linear_depth - focus_distance) / max(focus_range, 0.001), 0.0, 1.0);
    float lod = coc * max_blur_lod;
    ALBEDO = textureLod(screen_texture, SCREEN_UV, lod).rgb;
    ALPHA = 1.0;
}