shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D base_albedo : source_color, repeat_enable;
uniform sampler2D seam_mask : hint_default_black, repeat_enable;
uniform sampler2D base_normal : hint_normal, repeat_enable;
uniform vec4 seam_color : source_color = vec4(0.16, 0.17, 0.18, 1.0);
uniform float seam_strength : hint_range(0.0, 1.0) = 0.65;
uniform float seam_roughness : hint_range(0.0, 1.0) = 0.88;
uniform float uv_scale : hint_range(0.01, 50.0) = 1.0;

void fragment() {
    vec2 uv = UV * uv_scale;
    float seam = texture(seam_mask, uv).r * seam_strength;
    ALBEDO = mix(texture(base_albedo, uv).rgb, seam_color.rgb, seam);
    NORMAL_MAP = texture(base_normal, uv).rgb;
    ROUGHNESS = mix(0.42, seam_roughness, seam);
    METALLIC = 0.0;
}
