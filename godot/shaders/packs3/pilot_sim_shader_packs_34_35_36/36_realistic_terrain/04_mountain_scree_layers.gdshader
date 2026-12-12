shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D lower_layer : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D upper_layer : source_color, filter_linear_mipmap, repeat_enable;
uniform float world_scale = 0.08;
uniform float altitude_start = 100.0;
uniform float altitude_end = 900.0;
varying vec3 world_pos;
void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
    vec2 uv = world_pos.xz * world_scale;
    float h = smoothstep(altitude_start, altitude_end, world_pos.y);
    vec3 a = texture(lower_layer, uv).rgb;
    vec3 b = texture(upper_layer, uv * 1.7).rgb;
    ALBEDO = mix(a, b, h);
    ROUGHNESS = 0.94;
}