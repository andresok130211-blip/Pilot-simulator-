shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D droplet_normal : hint_normal, filter_linear, repeat_enable;
uniform float droplet_scale : hint_range(1.0, 80.0) = 24.0;
uniform float refraction_strength : hint_range(0.0, 0.04) = 0.008;
uniform float opacity : hint_range(0.0, 1.0) = 0.18;
uniform float flow_speed : hint_range(0.0, 2.0) = 0.12;
void fragment() {
    vec2 uv = UV * droplet_scale + vec2(0.0, TIME * flow_speed);
    vec3 n = texture(droplet_normal, uv).rgb * 2.0 - 1.0;
    vec2 refract_uv = clamp(SCREEN_UV + n.xy * refraction_strength, vec2(0.001), vec2(0.999));
    vec3 scene = texture(screen_texture, refract_uv).rgb;
    ALBEDO = scene;
    ROUGHNESS = 0.06;
    ALPHA = opacity * smoothstep(0.15, 0.8, length(n.xy));
}