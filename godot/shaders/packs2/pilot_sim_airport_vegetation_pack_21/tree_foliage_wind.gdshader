shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha, world_vertex_coords;

uniform sampler2D foliage_albedo : source_color;
uniform vec4 foliage_tint : source_color = vec4(0.92, 1.0, 0.88, 1.0);
uniform vec3 transmission_color : source_color = vec3(0.18, 0.28, 0.12);
uniform float alpha_cutoff = 0.38;
uniform float sway_speed = 0.8;
uniform float sway_strength = 0.12;
uniform float sway_phase_len = 0.7;

void vertex() {
    float mask = clamp(COLOR.r, 0.0, 1.0);
    float phase = dot(VERTEX.xz, vec2(0.73, 1.17)) * sway_phase_len;
    float wave = sin(phase + TIME * sway_speed);
    VERTEX.x += wave * sway_strength * mask;
    VERTEX.z += sin(phase * 1.31 + TIME * sway_speed * 0.83) * sway_strength * 0.55 * mask;
}

void fragment() {
    vec4 leaf = texture(foliage_albedo, UV) * foliage_tint;
    ALBEDO = leaf.rgb;
    ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
    BACKLIGHT = transmission_color * 0.25;
    ROUGHNESS = 0.88;
}
