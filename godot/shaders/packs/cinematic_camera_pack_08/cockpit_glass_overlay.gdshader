shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D dirt_texture : source_color, repeat_enable, filter_linear;
uniform float reflection_strength : hint_range(0.0, 1.0) = 0.12;
uniform float distortion : hint_range(0.0, 0.02) = 0.002;
uniform float dirt_strength : hint_range(0.0, 1.0) = 0.08;
uniform vec2 dirt_uv_scale = vec2(1.0, 1.0);
void fragment() {
    vec2 uv = SCREEN_UV;
    vec2 warp = (uv - 0.5) * distortion;
    vec3 scene = textureLod(screen_texture, clamp(uv + warp, vec2(0.001), vec2(0.999)), 0.0).rgb;
    vec3 dirt = texture(dirt_texture, uv * dirt_uv_scale).rgb;
    float fresnel_like = pow(clamp(abs(uv.y - 0.5) * 2.0, 0.0, 1.0), 3.0);
    vec3 reflection = mix(vec3(0.55, 0.68, 0.78), vec3(1.0), fresnel_like);
    scene = mix(scene, scene * reflection, reflection_strength);
    scene *= 1.0 - dirt_strength * (1.0 - dot(dirt, vec3(0.3333)));
    COLOR = vec4(scene, 1.0);
}