shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

uniform sampler2D stain_mask : hint_default_white;
uniform vec4 stain_color : source_color = vec4(0.095, 0.075, 0.045, 1.0);
uniform float opacity = 0.72;
uniform float roughness_value = 0.42;

void fragment() {
    float mask = texture(stain_mask, UV).r;
    ALBEDO = stain_color.rgb;
    ALPHA = mask * opacity;
    ROUGHNESS = roughness_value;
    METALLIC = 0.08;
}
