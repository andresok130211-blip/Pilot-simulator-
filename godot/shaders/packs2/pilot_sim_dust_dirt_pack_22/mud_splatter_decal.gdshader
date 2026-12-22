shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

uniform sampler2D splatter_texture : source_color;
uniform vec4 mud_color : source_color = vec4(0.24, 0.16, 0.085, 1.0);
uniform float opacity = 0.8;
uniform float roughness_value = 0.94;

void fragment() {
    vec4 s = texture(splatter_texture, UV);
    ALBEDO = s.rgb * mud_color.rgb;
    ALPHA = s.a * opacity;
    ROUGHNESS = roughness_value;
}
