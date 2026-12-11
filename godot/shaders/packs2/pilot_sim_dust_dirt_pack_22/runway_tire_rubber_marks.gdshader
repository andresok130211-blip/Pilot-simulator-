shader_type spatial;
render_mode cull_back;

uniform sampler2D surface_albedo : source_color;
uniform sampler2D surface_roughness : hint_default_white;
uniform float mark_strength = 0.55;
uniform float mark_scale = 24.0;
uniform vec4 rubber_tint : source_color = vec4(0.12, 0.115, 0.105, 1.0);

void fragment() {
    vec3 base = texture(surface_albedo, UV).rgb;
    float lane = smoothstep(0.42, 0.49, abs(fract(UV.x * mark_scale) - 0.5));
    float broken = 0.65 + 0.35 * sin(UV.y * 173.0 + sin(UV.x * 91.0));
    float mark = (1.0 - lane) * broken * mark_strength;
    ALBEDO = mix(base, base * rubber_tint.rgb, clamp(mark, 0.0, 0.85));
    ROUGHNESS = mix(texture(surface_roughness, UV).r, 0.96, mark);
}
