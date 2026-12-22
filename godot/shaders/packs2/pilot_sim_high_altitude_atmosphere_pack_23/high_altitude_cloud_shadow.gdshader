shader_type spatial;

uniform sampler2D cloud_shadow_texture : hint_default_white;
uniform float shadow_strength = 0.28;
uniform float shadow_scale = 1.0;
uniform float shadow_speed = 0.006;
uniform vec2 wind_direction = vec2(1.0, 0.25);

void fragment() {
    vec2 uv = UV * shadow_scale + wind_direction * TIME * shadow_speed;
    float shadow = texture(cloud_shadow_texture, uv).r;
    float factor = 1.0 - (1.0 - shadow) * shadow_strength;
    ALBEDO = vec3(factor);
    ROUGHNESS = 1.0;
}
