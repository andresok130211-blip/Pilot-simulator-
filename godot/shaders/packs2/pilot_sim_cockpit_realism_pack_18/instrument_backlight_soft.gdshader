shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D mask_texture;
uniform vec4 light_color : source_color = vec4(0.28, 0.78, 0.55, 1.0);
uniform float intensity : hint_range(0.0, 6.0) = 1.25;
uniform float falloff : hint_range(0.2, 5.0) = 1.6;
uniform float pulse_amount : hint_range(0.0, 0.2) = 0.015;

void fragment() {
    float mask = pow(clamp(texture(mask_texture, UV).r, 0.0, 1.0), falloff);
    float pulse = 1.0 + sin(TIME * 1.7) * pulse_amount;
    ALBEDO = light_color.rgb * mask * intensity * pulse;
    EMISSION = light_color.rgb * mask * intensity * pulse;
}
