shader_type spatial;

uniform sampler2D ground_albedo : source_color;
uniform sampler2D ground_normal : hint_normal;
uniform sampler2D ground_roughness : hint_default_white;
uniform float uv_scale = 2.0;
uniform float color_variation = 0.12;
uniform vec4 ground_tint : source_color = vec4(0.82, 0.76, 0.62, 1.0);

void fragment() {
    vec2 uv = UV * uv_scale;
    vec3 col = texture(ground_albedo, uv).rgb * ground_tint.rgb;
    float grain = fract(sin(dot(floor(uv * 13.0), vec2(127.1, 311.7))) * 43758.5453);
    ALBEDO = col * (1.0 - color_variation + grain * color_variation * 2.0);
    NORMAL_MAP = texture(ground_normal, uv).rgb;
    ROUGHNESS = clamp(texture(ground_roughness, uv).r, 0.78, 1.0);
}
