shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.72, 0.74, 0.76, 1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_albedo_texture = false;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_normal_texture = false;
uniform float roughness : hint_range(0.0, 1.0) = 0.82;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;

void fragment() {
    vec4 tex = use_albedo_texture ? texture(albedo_texture, UV) : vec4(1.0);
    ALBEDO = base_color.rgb * tex.rgb;
    ALPHA = base_color.a * tex.a;
    if (use_normal_texture) {
        NORMAL_MAP = texture(normal_texture, UV).rgb;
    }
    ROUGHNESS = roughness;
    METALLIC = metallic;
}
