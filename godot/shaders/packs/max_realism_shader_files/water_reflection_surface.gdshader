shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

uniform vec4 water_color : source_color = vec4(0.035, 0.16, 0.22, 1.0);
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float wave_scale : hint_range(0.1, 20.0) = 3.5;
uniform float wave_speed = 0.035;
uniform float roughness : hint_range(0.0, 0.5) = 0.08;
uniform float metallic : hint_range(0.0, 1.0) = 0.12;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.7;

void fragment() {
    vec2 uv1 = UV * wave_scale + vec2(TIME * wave_speed, TIME * wave_speed * 0.63);
    vec2 uv2 = UV * wave_scale * 1.73 - vec2(TIME * wave_speed * 0.7, TIME * wave_speed);
    vec3 n1 = texture(normal_tex, uv1).rgb;
    vec3 n2 = texture(normal_tex, uv2).rgb;
    NORMAL_MAP = normalize(mix(vec3(0.5,0.5,1.0), (n1 + n2) * 0.5, normal_strength));
    NORMAL_MAP_DEPTH = 1.0;
    ALBEDO = water_color.rgb;
    ROUGHNESS = roughness;
    METALLIC = metallic;
    SPECULAR = 0.92;
}
