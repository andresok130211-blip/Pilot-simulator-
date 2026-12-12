shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec4 plume_color : source_color = vec4(0.55, 0.62, 0.72, 0.24);
uniform float emission_strength : hint_range(0.0, 10.0) = 1.2;
uniform float fade_power : hint_range(0.2, 5.0) = 1.8;
void fragment() {
    float radial = length(UV - vec2(0.5)) * 2.0;
    float edge = 1.0 - smoothstep(0.45, 1.0, radial);
    float along = pow(clamp(1.0 - UV.y, 0.0, 1.0), fade_power);
    float a = edge * along * plume_color.a;
    ALBEDO = plume_color.rgb;
    EMISSION = plume_color.rgb * emission_strength * a;
    ALPHA = a;
}