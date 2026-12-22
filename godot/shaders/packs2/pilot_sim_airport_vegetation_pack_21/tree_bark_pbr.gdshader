shader_type spatial;

uniform sampler2D bark_albedo : source_color;
uniform sampler2D bark_normal : hint_normal;
uniform sampler2D bark_roughness : hint_default_white;
uniform float texture_scale = 1.0;
uniform vec4 bark_tint : source_color = vec4(0.78, 0.70, 0.58, 1.0);

void fragment() {
    vec2 uv = UV * texture_scale;
    ALBEDO = texture(bark_albedo, uv).rgb * bark_tint.rgb;
    NORMAL_MAP = texture(bark_normal, uv).rgb;
    ROUGHNESS = clamp(texture(bark_roughness, uv).r, 0.55, 1.0);
}
