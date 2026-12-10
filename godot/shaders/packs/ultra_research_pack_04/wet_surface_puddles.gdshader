shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D asphalt_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D puddle_mask : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec2 uv_scale = vec2(1.0);
uniform float wetness : hint_range(0.0, 1.0) = 0.75;
uniform float puddle_roughness : hint_range(0.0, 1.0) = 0.06;
uniform float dry_roughness : hint_range(0.0, 1.0) = 0.82;
uniform float puddle_contrast : hint_range(0.5, 3.0) = 1.4;
uniform vec3 wet_tint : source_color = vec3(0.58, 0.64, 0.69);

void fragment() {
    vec2 uv = UV * uv_scale;
    vec3 base = texture(asphalt_tex, uv).rgb;
    float mask = texture(puddle_mask, uv).r;
    mask = clamp((mask - 0.5) * puddle_contrast + 0.5, 0.0, 1.0);
    float wet_mask = wetness * mask;
    ALBEDO = mix(base, base * wet_tint, wet_mask * 0.55);
    NORMAL_MAP = texture(normal_tex, uv).rgb;
    ROUGHNESS = mix(dry_roughness, puddle_roughness, wet_mask);
    METALLIC = 0.0;
}
