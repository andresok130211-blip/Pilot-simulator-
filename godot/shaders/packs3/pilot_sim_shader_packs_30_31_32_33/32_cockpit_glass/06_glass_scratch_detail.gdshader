shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
uniform sampler2D scratch_texture : filter_linear_mipmap, repeat_enable;
uniform vec4 scratch_color : source_color = vec4(0.72, 0.82, 0.88, 0.16);
uniform float scratch_scale = 3.0;
uniform float scratch_strength : hint_range(0.0, 1.0) = 0.2;
void fragment() {
    float s = texture(scratch_texture, UV * scratch_scale).r;
    ALBEDO = scratch_color.rgb;
    ROUGHNESS = mix(0.08, 0.55, s);
    ALPHA = s * scratch_strength * scratch_color.a;
}