shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;

uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float reflection_strength : hint_range(0.0, 1.0) = 0.55;
uniform float ray_step : hint_range(0.05, 2.0) = 0.35;
uniform float max_distance : hint_range(1.0, 80.0) = 28.0;
uniform float depth_thickness : hint_range(0.01, 2.0) = 0.22;
uniform int max_steps : hint_range(8, 64) = 40;
uniform float edge_fade : hint_range(0.0, 0.3) = 0.08;

vec3 view_position(vec2 uv) {
    float d = textureLod(scene_depth, uv, 0.0).r;
    vec4 p = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, d, 1.0);
    return p.xyz / max(p.w, 0.00001);
}

void fragment() {
    vec2 uv = SCREEN_UV;
    vec3 source_color = textureLod(scene_color, uv, 0.0).rgb;
    float depth = textureLod(scene_depth, uv, 0.0).r;
    if (depth >= 0.99999) {
        ALBEDO = source_color;
        return;
    }

    vec2 px = 1.0 / VIEWPORT_SIZE;
    vec3 p = view_position(uv);
    vec3 px_pos = view_position(clamp(uv + vec2(px.x, 0.0), vec2(0.001), vec2(0.999)));
    vec3 py_pos = view_position(clamp(uv + vec2(0.0, px.y), vec2(0.001), vec2(0.999)));
    vec3 normal = normalize(cross(px_pos - p, py_pos - p));
    if (dot(normal, -p) < 0.0) normal = -normal;

    vec3 incident = normalize(p);
    vec3 direction = normalize(reflect(incident, normal));
    vec3 hit_color = vec3(0.0);
    float hit = 0.0;
    float travel = ray_step;

    for (int i = 0; i < 64; i++) {
        if (i >= max_steps || travel > max_distance || hit > 0.5) break;
        vec3 sample_pos = p + direction * travel;
        vec4 projected = PROJECTION_MATRIX * vec4(sample_pos, 1.0);
        vec2 sample_uv = projected.xy / max(projected.w, 0.00001) * 0.5 + 0.5;
        if (sample_uv.x <= 0.002 || sample_uv.y <= 0.002 || sample_uv.x >= 0.998 || sample_uv.y >= 0.998) break;

        float scene_d = textureLod(scene_depth, sample_uv, 0.0).r;
        if (scene_d < 0.99999) {
            vec3 scene_pos = view_position(sample_uv);
            float delta = sample_pos.z - scene_pos.z;
            if (abs(delta) < depth_thickness && travel > ray_step * 2.0) {
                hit_color = textureLod(scene_color, sample_uv, 0.0).rgb;
                hit = 1.0;
            }
        }
        travel += ray_step * (1.0 + travel * 0.025);
    }

    float fade_x = smoothstep(0.0, edge_fade, min(uv.x, 1.0 - uv.x));
    float fade_y = smoothstep(0.0, edge_fade, min(uv.y, 1.0 - uv.y));
    float fade_distance = 1.0 - smoothstep(max_distance * 0.55, max_distance, travel);
    float weight = hit * reflection_strength * fade_x * fade_y * fade_distance;
    ALBEDO = mix(source_color, hit_color, clamp(weight, 0.0, 1.0));
}
