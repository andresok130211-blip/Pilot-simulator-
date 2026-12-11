shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec4 base_color : source_color = vec4(0.68, 0.72, 0.75, 1.0);
uniform vec4 rivet_color : source_color = vec4(0.31, 0.34, 0.36, 1.0);
uniform float rivet_density = 90.0;
uniform float rivet_radius : hint_range(0.01, 0.25) = 0.055;
uniform float line_width : hint_range(0.001, 0.08) = 0.012;
uniform float panel_frequency = 5.0;
uniform float relief_strength : hint_range(0.0, 0.08) = 0.018;

void fragment() {
    vec2 p = UV * rivet_density;
    vec2 cell = fract(p) - 0.5;
    float rivet = 1.0 - smoothstep(rivet_radius, rivet_radius + 0.025, length(cell));
    vec2 panel = abs(fract(UV * panel_frequency) - 0.5);
    float seam = 1.0 - smoothstep(line_width, line_width + 0.01, min(panel.x, panel.y));
    float detail = max(rivet * 0.75, seam * 0.55);
    ALBEDO = mix(base_color.rgb, rivet_color.rgb, detail);
    float bump = (rivet - seam * 0.35) * relief_strength;
    NORMAL = normalize(vec3(dFdx(bump), dFdy(bump), 1.0));
    ROUGHNESS = mix(0.38, 0.62, detail);
    METALLIC = 0.42;
}
