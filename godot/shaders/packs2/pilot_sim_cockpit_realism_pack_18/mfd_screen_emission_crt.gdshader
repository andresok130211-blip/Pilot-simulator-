shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D display_texture : source_color;
uniform vec4 emission_tint : source_color = vec4(0.68, 0.9, 0.82, 1.0);
uniform float emission_energy : hint_range(0.0, 8.0) = 1.8;
uniform float scanline_strength : hint_range(0.0, 0.5) = 0.08;
uniform float scanline_density = 480.0;
uniform float pixel_grid_strength : hint_range(0.0, 0.3) = 0.025;

void fragment() {
    vec4 tex = texture(display_texture, UV);
    float scan = 1.0 - scanline_strength * (0.5 + 0.5 * sin(UV.y * scanline_density * 6.28318));
    vec2 grid_uv = fract(UV * vec2(800.0, 480.0));
    float grid = 1.0 - pixel_grid_strength * step(0.985, max(grid_uv.x, grid_uv.y));
    ALBEDO = tex.rgb * emission_tint.rgb * scan * grid;
    EMISSION = tex.rgb * emission_tint.rgb * emission_energy * scan;
    ALPHA = tex.a;
}
