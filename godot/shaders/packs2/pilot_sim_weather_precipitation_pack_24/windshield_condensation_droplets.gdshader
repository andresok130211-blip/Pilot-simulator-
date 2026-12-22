shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform sampler2D scene_or_tint_texture : source_color;
uniform sampler2D droplet_normal : hint_normal;
uniform float droplet_strength = 0.035;
uniform float droplet_scale = 1.0;
uniform float streak_speed = 0.08;
uniform vec4 glass_tint : source_color = vec4(0.72, 0.84, 0.92, 0.24);

void fragment() {
    vec2 uv = UV * droplet_scale;
    uv.y += TIME * streak_speed;
    vec3 n = texture(droplet_normal, uv).rgb * 2.0 - 1.0;
    vec2 warped_uv = clamp(UV + n.xy * droplet_strength, vec2(0.001), vec2(0.999));
    vec4 base = texture(scene_or_tint_texture, warped_uv);
    ALBEDO = mix(base.rgb, glass_tint.rgb, glass_tint.a);
    ALPHA = 1.0;
}
