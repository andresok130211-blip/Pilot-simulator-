shader_type spatial;
render_mode cull_back;

uniform sampler2D ground_albedo : source_color;
uniform sampler2D ground_roughness : hint_default_white;
uniform vec4 dry_tint : source_color = vec4(0.58, 0.48, 0.25, 1.0);
uniform vec4 green_tint : source_color = vec4(0.52, 0.72, 0.34, 1.0);
uniform float dry_amount = 0.65;
uniform float patch_scale = 9.0;

void fragment() {
    vec3 tex = texture(ground_albedo, UV).rgb;
    float patch = 0.5 + 0.5 * sin(UV.x * patch_scale + sin(UV.y * patch_scale * 0.7));
    vec3 tint = mix(green_tint.rgb, dry_tint.rgb, clamp(dry_amount * patch, 0.0, 1.0));
    ALBEDO = tex * tint;
    ROUGHNESS = max(0.88, texture(ground_roughness, UV).r);
}
