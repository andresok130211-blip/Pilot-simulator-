shader_type spatial;
render_mode cull_back;

uniform sampler2D grass_albedo : source_color;
uniform sampler2D grass_roughness : hint_default_white;
uniform vec4 tint_a : source_color = vec4(0.72, 0.88, 0.62, 1.0);
uniform vec4 tint_b : source_color = vec4(1.0, 0.91, 0.70, 1.0);
uniform float variation_scale = 0.08;
uniform float roughness_value = 0.94;

void fragment() {
    vec3 base = texture(grass_albedo, UV).rgb;
    float n = fract(sin(dot(floor(UV * 18.0), vec2(127.1, 311.7))) * 43758.5453);
    vec3 tint = mix(tint_a.rgb, tint_b.rgb, n);
    ALBEDO = base * tint * (1.0 - variation_scale + n * variation_scale * 2.0);
    ROUGHNESS = clamp(texture(grass_roughness, UV).r * roughness_value, 0.0, 1.0);
}
