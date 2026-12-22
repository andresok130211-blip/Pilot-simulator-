shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque;

uniform sampler2D condensation_noise : repeat_enable, filter_linear;
uniform sampler2D condensation_normal : hint_normal, repeat_enable, filter_linear;
uniform float fog_amount : hint_range(0.0, 1.0) = 0.28;
uniform float edge_clearance : hint_range(0.0, 1.0) = 0.18;
uniform vec3 fog_tint : source_color = vec3(0.78, 0.84, 0.88);
uniform float droplet_scale = 5.0;

void fragment() {
    vec2 uv = UV;
    float edge = smoothstep(0.0, edge_clearance, uv.x) *
                 smoothstep(0.0, edge_clearance, 1.0 - uv.x) *
                 smoothstep(0.0, edge_clearance, uv.y) *
                 smoothstep(0.0, edge_clearance, 1.0 - uv.y);
    float noise = texture(condensation_noise, uv * droplet_scale).r;
    float fog = smoothstep(0.38, 0.78, noise) * fog_amount * edge;
    NORMAL_MAP = texture(condensation_normal, uv * droplet_scale).rgb;
    NORMAL_MAP_DEPTH = fog * 0.22;
    ALBEDO = mix(ALBEDO, fog_tint, fog * 0.42);
    ROUGHNESS = mix(ROUGHNESS, 0.82, fog);
    ALPHA = mix(0.12, 0.78, fog);
}
