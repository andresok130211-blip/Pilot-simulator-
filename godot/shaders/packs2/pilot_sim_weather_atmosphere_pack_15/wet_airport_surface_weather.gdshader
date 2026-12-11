shader_type spatial;
render_mode blend_mix;

uniform sampler2D wet_noise : repeat_enable, filter_linear;
uniform sampler2D wet_normal : hint_normal, repeat_enable, filter_linear;
uniform float wetness : hint_range(0.0, 1.0) = 0.7;
uniform float puddle_amount : hint_range(0.0, 1.0) = 0.28;
uniform vec3 wet_tint : source_color = vec3(0.72, 0.78, 0.84);
uniform float puddle_scale = 4.0;

void fragment() {
    float noise = texture(wet_noise, UV * puddle_scale).r;
    float puddle = smoothstep(0.56, 0.82, noise) * puddle_amount * wetness;
    ALBEDO = mix(ALBEDO, wet_tint, wetness * 0.08);
    ROUGHNESS = clamp(ROUGHNESS * (1.0 - wetness * 0.72) + puddle * 0.08, 0.035, 1.0);
    NORMAL_MAP = texture(wet_normal, UV * puddle_scale).rgb;
    NORMAL_MAP_DEPTH = wetness * 0.32;
    METALLIC = mix(METALLIC, 0.0, wetness);
}
