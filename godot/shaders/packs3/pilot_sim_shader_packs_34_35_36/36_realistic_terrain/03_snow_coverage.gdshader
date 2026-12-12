shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D base_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D snow_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 snow_color : source_color = vec3(0.88, 0.92, 0.96);
uniform float snow_level : hint_range(-1.0, 1.0) = 0.2;
uniform float transition : hint_range(0.01, 1.0) = 0.25;
uniform float noise_scale = 4.0;
varying vec3 world_pos;
varying vec3 world_norm;
void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_norm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
    float n = texture(snow_noise, world_pos.xz * noise_scale).r * 0.12;
    float up = dot(normalize(world_norm), vec3(0.0, 1.0, 0.0));
    float mask = smoothstep(snow_level - transition, snow_level + transition, up + n);
    ALBEDO = mix(texture(base_albedo, UV).rgb, snow_color, mask);
    ROUGHNESS = mix(0.9, 0.78, mask);
    METALLIC = 0.0;
}