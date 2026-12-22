shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform sampler2D dust_texture : source_color;
uniform vec4 dust_color : source_color = vec4(0.62, 0.52, 0.37, 0.55);
uniform float opacity = 0.55;
uniform float soft_edge = 0.18;

void fragment() {
    vec4 tex = texture(dust_texture, UV);
    float edge = smoothstep(0.0, soft_edge, min(min(UV.x, 1.0-UV.x), min(UV.y, 1.0-UV.y)));
    ALBEDO = tex.rgb * dust_color.rgb;
    ALPHA = tex.a * dust_color.a * opacity * edge;
}
