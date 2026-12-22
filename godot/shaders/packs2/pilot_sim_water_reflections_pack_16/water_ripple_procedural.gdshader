shader_type spatial;
render_mode blend_mix, cull_back;

uniform vec4 shallow_color : source_color = vec4(0.12, 0.34, 0.39, 1.0);
uniform vec4 deep_color : source_color = vec4(0.015, 0.075, 0.11, 1.0);
uniform float ripple_frequency = 34.0;
uniform float ripple_speed = 1.2;
uniform float ripple_strength : hint_range(0.0, 0.15) = 0.035;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.18;

void fragment() {
    vec2 p = UV * ripple_frequency;
    float wave_a = sin(p.x + TIME * ripple_speed + sin(p.y * 0.7));
    float wave_b = cos(p.y * 1.13 - TIME * ripple_speed * 0.83);
    float wave = (wave_a + wave_b) * 0.5;
    float depth_mix = clamp(UV.y * 0.7 + 0.25, 0.0, 1.0);
    ALBEDO = mix(shallow_color.rgb, deep_color.rgb, depth_mix);
    float slope_x = cos(p.x + TIME * ripple_speed) * ripple_strength;
    float slope_y = sin(p.y - TIME * ripple_speed) * ripple_strength;
    NORMAL = normalize(vec3(-slope_x, -slope_y, 1.0));
    ROUGHNESS = roughness_value + abs(wave) * 0.08;
    SPECULAR = 0.8;
}
