shader_type spatial;

uniform sampler2D grass_texture : source_color;
uniform sampler2D soil_texture : source_color;
uniform sampler2D grass_normal : hint_normal;
uniform sampler2D soil_normal : hint_normal;
uniform float blend_width = 0.18;
uniform float uv_scale = 1.0;
uniform float soil_roughness = 0.96;

void fragment() {
    vec2 uv = UV * uv_scale;
    float mask = smoothstep(0.5 - blend_width, 0.5 + blend_width, COLOR.r);
    vec3 grass = texture(grass_texture, uv).rgb;
    vec3 soil = texture(soil_texture, uv).rgb;
    ALBEDO = mix(soil, grass, mask);
    NORMAL_MAP = normalize(mix(texture(soil_normal, uv).rgb, texture(grass_normal, uv).rgb, mask));
    ROUGHNESS = soil_roughness;
}
