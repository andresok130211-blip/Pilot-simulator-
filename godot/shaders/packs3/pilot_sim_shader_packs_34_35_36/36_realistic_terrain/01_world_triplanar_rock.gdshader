shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float scale = 0.12;
uniform float blend_sharpness : hint_range(1.0, 12.0) = 4.0;
varying vec3 world_position;
varying vec3 world_normal;
void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
    vec3 w = pow(abs(normalize(world_normal)), vec3(blend_sharpness));
    w /= max(w.x + w.y + w.z, 0.0001);
    vec3 p = world_position * scale;
    vec3 x = texture(rock_albedo, p.zy).rgb;
    vec3 y = texture(rock_albedo, p.xz).rgb;
    vec3 z = texture(rock_albedo, p.xy).rgb;
    ALBEDO = x * w.x + y * w.y + z * w.z;
    ROUGHNESS = 0.92;
    METALLIC = 0.0;
}