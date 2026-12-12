shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D paint_albedo : source_color, repeat_enable;
uniform sampler2D paint_normal : hint_normal, repeat_enable;
uniform sampler2D paint_roughness : hint_default_white, repeat_enable;
uniform sampler2D dirt_mask : hint_default_black, repeat_enable;
uniform vec4 dirt_tint : source_color = vec4(0.28, 0.27, 0.24, 1.0);
uniform float dirt_strength : hint_range(0.0, 1.0) = 0.18;
uniform float normal_depth : hint_range(0.0, 2.0) = 1.0;
uniform float uv_scale : hint_range(0.01, 50.0) = 1.0;

void fragment() {
    vec2 uv = UV * uv_scale;
    float dirt = texture(dirt_mask, uv).r * dirt_strength;
    ALBEDO = mix(texture(paint_albedo, uv).rgb, dirt_tint.rgb, dirt);
    NORMAL_MAP = texture(paint_normal, uv).rgb;
    NORMAL_MAP_DEPTH = normal_depth;
    ROUGHNESS = texture(paint_roughness, uv).r;
    METALLIC = 0.0;
}
