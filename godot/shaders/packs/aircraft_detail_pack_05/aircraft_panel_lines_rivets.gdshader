shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D base_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 panel_scale = vec2(18.0, 8.0);
uniform float line_width : hint_range(0.002, 0.08) = 0.018;
uniform float line_depth : hint_range(0.0, 1.0) = 0.28;
uniform float rivet_size : hint_range(0.005, 0.12) = 0.035;
uniform float rivet_strength : hint_range(0.0, 1.0) = 0.18;
uniform vec3 line_tint : source_color = vec3(0.55, 0.56, 0.57);

void fragment() {
    vec2 grid_uv = UV * panel_scale;
    vec2 cell = fract(grid_uv);
    float edge = min(min(cell.x, 1.0 - cell.x), min(cell.y, 1.0 - cell.y));
    float line = 1.0 - smoothstep(line_width, line_width + 0.012, edge);
    vec2 local = abs(cell - 0.5);
    float rivet_d = length(local - vec2(0.0, 0.0));
    float rivet = 1.0 - smoothstep(rivet_size, rivet_size + 0.025, rivet_d);
    vec3 base = texture(base_tex, UV).rgb;
    vec3 n = texture(normal_tex, UV).rgb;
    n.xy -= vec2(line * line_depth * 0.08);
    ALBEDO = mix(base, base * line_tint, line * line_depth);
    ALBEDO *= 1.0 - rivet * rivet_strength * 0.22;
    NORMAL_MAP = n;
    ROUGHNESS = mix(0.3, 0.62, line);
    METALLIC = 0.28;
}
