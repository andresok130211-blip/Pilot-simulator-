shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D asphalt_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float uv_scale = 10.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
void fragment() {
    vec2 uv = UV * uv_scale;
    vec3 orm = texture(orm_tex, uv).rgb;
    ALBEDO = texture(asphalt_tex, uv).rgb;
    NORMAL_MAP = texture(normal_tex, uv).rgb;
    ROUGHNESS = mix(orm.g, max(0.07, orm.g * 0.35), wetness);
    METALLIC = orm.b * 0.05;
}