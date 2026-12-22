shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform sampler2D streak_texture : source_color;
uniform vec4 rain_tint : source_color = vec4(0.72, 0.84, 0.96, 0.62);
uniform float opacity = 0.65;
uniform float animation_speed = 1.8;

void fragment() {
    vec2 uv = UV;
    uv.y = fract(uv.y + TIME * animation_speed);
    vec4 tex = texture(streak_texture, uv);
    ALBEDO = rain_tint.rgb * tex.rgb;
    ALPHA = tex.a * rain_tint.a * opacity;
}
