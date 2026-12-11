shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec4 metal_color : source_color = vec4(0.22, 0.25, 0.25, 1.0);
uniform vec4 recess_color : source_color = vec4(0.045, 0.052, 0.052, 1.0);
uniform float bar_frequency = 36.0;
uniform float bar_width : hint_range(0.01, 0.45) = 0.16;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.82;
uniform float rust_amount : hint_range(0.0, 1.0) = 0.12;

void fragment() {
    float bars = step(bar_width, fract(UV.x * bar_frequency));
    float crossbars = step(0.88, fract(UV.y * 5.0));
    float metal_mask = max(bars, crossbars);
    vec3 rust = vec3(0.28, 0.13, 0.065) * rust_amount;
    ALBEDO = mix(recess_color.rgb, metal_color.rgb - rust, metal_mask);
    ROUGHNESS = mix(0.94, 0.58, metal_mask);
    METALLIC = metal_mask * metallic_value;
}
