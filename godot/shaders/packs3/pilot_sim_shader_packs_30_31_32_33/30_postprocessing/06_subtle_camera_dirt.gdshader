shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D dirt_texture : filter_linear, repeat_enable;
uniform float intensity : hint_range(0.0, 0.25) = 0.035;
uniform float scale = 1.0;
void fragment() {
    vec3 c = texture(screen_texture, SCREEN_UV).rgb;
    float dirt = texture(dirt_texture, SCREEN_UV * scale).r;
    float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
    c += c * dirt * intensity * smoothstep(0.35, 1.0, lum);
    COLOR = vec4(c, 1.0);
}