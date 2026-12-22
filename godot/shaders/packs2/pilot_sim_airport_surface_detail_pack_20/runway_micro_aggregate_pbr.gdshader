shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D albedo_texture : source_color, repeat_enable;
uniform sampler2D normal_texture : hint_normal, repeat_enable;
uniform sampler2D roughness_texture : repeat_enable;
uniform vec4 surface_tint : source_color = vec4(0.34, 0.35, 0.34, 1.0);
uniform float uv_scale = 18.0;
uniform float roughness_multiplier : hint_range(0.2, 2.0) = 1.0;

void fragment() {
    vec2 uv = UV * uv_scale;
    ALBEDO = texture(albedo_texture, uv).rgb * surface_tint.rgb;
    NORMAL_MAP = texture(normal_texture, uv).rgb;
    ROUGHNESS = clamp(texture(roughness_texture, uv).r * roughness_multiplier, 0.0, 1.0);
    METALLIC = 0.0;
}
