shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec3 lightning_color : source_color = vec3(0.72, 0.84, 1.0);
uniform float flash_strength : hint_range(0.0, 12.0) = 0.0;
uniform float branch_glow : hint_range(0.0, 4.0) = 1.6;
uniform sampler2D lightning_mask : hint_default_white, filter_linear;

void fragment() {
    float mask = texture(lightning_mask, UV).r;
    float core = pow(mask, 2.4);
    float glow = pow(mask, 0.65) * branch_glow;
    EMISSION = lightning_color * (core * 7.0 + glow) * flash_strength;
    ALPHA = clamp(mask * flash_strength, 0.0, 1.0);
}
