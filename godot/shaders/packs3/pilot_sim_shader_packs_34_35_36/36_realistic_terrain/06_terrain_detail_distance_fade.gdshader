shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D near_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D far_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform float near_scale = 24.0;
uniform float far_scale = 3.0;
uniform float fade_start = 250.0;
uniform float fade_end = 1200.0;
varying float camera_distance;
void vertex() {
    vec3 view_pos = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
    camera_distance = length(view_pos);
}
void fragment() {
    vec3 near_c = texture(near_albedo, UV * near_scale).rgb;
    vec3 far_c = texture(far_albedo, UV * far_scale).rgb;
    float f = smoothstep(fade_start, fade_end, camera_distance);
    ALBEDO = mix(near_c, far_c, f);
    ROUGHNESS = 0.92;
}