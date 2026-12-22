shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, depth_prepass_alpha;

uniform sampler2D leaf_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D leaf_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 leaf_tint : source_color = vec4(0.78, 0.88, 0.72, 1.0);
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.42;
uniform float roughness : hint_range(0.0, 1.0) = 0.86;
uniform bool use_leaf_normal = false;

void fragment() {
    vec4 leaf = texture(leaf_texture, UV) * leaf_tint;
    ALBEDO = leaf.rgb;
    ALPHA = leaf.a;
    ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
    if (use_leaf_normal) {
        NORMAL_MAP = texture(leaf_normal, UV).rgb;
    }
    ROUGHNESS = roughness;
    METALLIC = 0.0;
}
