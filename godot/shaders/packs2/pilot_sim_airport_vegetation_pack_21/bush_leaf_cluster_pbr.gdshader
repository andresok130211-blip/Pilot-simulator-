shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

uniform sampler2D leaf_albedo : source_color;
uniform sampler2D leaf_normal : hint_normal;
uniform float alpha_cutoff = 0.42;
uniform float roughness_value = 0.82;
uniform vec4 leaf_tint : source_color = vec4(0.88, 1.0, 0.82, 1.0);
uniform vec3 backlight_tint : source_color = vec3(0.18, 0.28, 0.10);
uniform float backlight_strength = 0.22;

void fragment() {
    vec4 tex = texture(leaf_albedo, UV) * leaf_tint;
    ALBEDO = tex.rgb;
    ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
    NORMAL_MAP = texture(leaf_normal, UV).rgb;
    ROUGHNESS = roughness_value;
    BACKLIGHT = backlight_tint * backlight_strength;
}
