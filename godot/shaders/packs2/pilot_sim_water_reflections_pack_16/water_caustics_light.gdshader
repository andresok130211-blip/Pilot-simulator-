shader_type spatial;
render_mode blend_add, cull_back, unshaded;

uniform sampler2D caustics_texture;
uniform vec3 caustics_color : source_color = vec3(0.35, 0.72, 0.78);
uniform float caustics_scale = 3.0;
uniform float caustics_speed = 0.12;
uniform float intensity : hint_range(0.0, 3.0) = 0.8;
uniform float contrast : hint_range(0.1, 4.0) = 1.5;

void fragment() {
    vec2 uv1 = UV * caustics_scale + vec2(TIME * caustics_speed, TIME * caustics_speed * 0.41);
    vec2 uv2 = UV * caustics_scale * 1.37 + vec2(-TIME * caustics_speed * 0.73, TIME * caustics_speed);
    float c1 = texture(caustics_texture, uv1).r;
    float c2 = texture(caustics_texture, uv2).r;
    float pattern = pow(clamp((c1 * c2) * 2.0, 0.0, 1.0), contrast);
    ALBEDO = caustics_color * pattern * intensity;
}
