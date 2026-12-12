shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D base_albedo : source_color, repeat_enable;
uniform sampler2D rivet_normal : hint_normal, repeat_enable;
uniform sampler2D rivet_mask : hint_default_black, repeat_enable;
uniform float rivet_depth : hint_range(0.0, 2.0) = 0.8;
uniform float rivet_roughness : hint_range(0.0, 1.0) = 0.32;
uniform float uv_scale : hint_range(0.01, 80.0) = 1.0;

void fragment() {
    vec2 uv = UV * uv_scale;
    float mask = texture(rivet_mask, uv).r;
    ALBEDO = texture(base_albedo, uv).rgb;
    NORMAL_MAP = texture(rivet_normal, uv).rgb;
    NORMAL_MAP_DEPTH = mask * rivet_depth;
    ROUGHNESS = mix(0.58, rivet_roughness, mask);
    METALLIC = 0.25;
}
