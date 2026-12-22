shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float world_scale : hint_range(0.01, 2.0) = 0.18;
uniform float triplanar_sharpness : hint_range(1.0, 12.0) = 4.0;
uniform float rock_slope_start : hint_range(0.0, 1.0) = 0.22;
uniform float rock_slope_end : hint_range(0.0, 1.0) = 0.58;
uniform float roughness : hint_range(0.2, 1.0) = 0.88;

vec4 tri_sample(sampler2D tex, vec3 p, vec3 w) {
    vec4 x = texture(tex, p.zy);
    vec4 y = texture(tex, p.xz);
    vec4 z = texture(tex, p.xy);
    return x * w.x + y * w.y + z * w.z;
}
void fragment() {
    vec3 wp = VERTEX;
    vec3 n = normalize(NORMAL);
    vec3 blend = pow(abs(n), vec3(triplanar_sharpness));
    blend /= max(blend.x + blend.y + blend.z, 0.0001);

    vec3 p = wp * world_scale;
    vec3 grass = tri_sample(grass_tex, p, blend).rgb;
    vec3 rock = tri_sample(rock_tex, p, blend).rgb;
    float slope = 1.0 - abs(n.y);
    float rock_mask = smoothstep(rock_slope_start, rock_slope_end, slope);
    ALBEDO = mix(grass, rock, rock_mask);
    ROUGHNESS = roughness;
    METALLIC = 0.0;
    SPECULAR = 0.22;
}
