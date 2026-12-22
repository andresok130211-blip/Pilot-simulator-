shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D base_albedo : source_color, repeat_enable;
uniform sampler2D soot_mask : hint_default_black, repeat_enable;
uniform sampler2D base_normal : hint_normal, repeat_enable;
uniform vec4 soot_color : source_color = vec4(0.075, 0.068, 0.06, 1.0);
uniform float soot_strength : hint_range(0.0, 1.0) = 0.7;
uniform float heat_tint_strength : hint_range(0.0, 1.0) = 0.12;
uniform vec4 heat_tint : source_color = vec4(0.30, 0.22, 0.16, 1.0);

void fragment() {
    float soot = texture(soot_mask, UV).r * soot_strength;
    vec3 base = texture(base_albedo, UV).rgb;
    vec3 stained = mix(base, soot_color.rgb, soot);
    ALBEDO = mix(stained, stained * heat_tint.rgb, heat_tint_strength * soot);
    NORMAL_MAP = texture(base_normal, UV).rgb;
    ROUGHNESS = mix(0.48, 0.92, soot);
    METALLIC = 0.0;
}
