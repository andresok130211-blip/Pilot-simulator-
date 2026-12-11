shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;

uniform sampler2D condensation_mask;
uniform sampler2D droplet_normal : hint_normal;
uniform vec4 fog_tint : source_color = vec4(0.72, 0.82, 0.86, 1.0);
uniform float fog_opacity : hint_range(0.0, 0.5) = 0.12;
uniform float droplet_strength : hint_range(0.0, 1.0) = 0.18;
uniform float flow_speed = 0.012;

void fragment() {
    vec2 flow_uv = UV + vec2(TIME * flow_speed, -TIME * flow_speed * 0.6);
    float mask = texture(condensation_mask, flow_uv).r;
    vec3 n = texture(droplet_normal, flow_uv).rgb * 2.0 - 1.0;
    ALBEDO = fog_tint.rgb * (0.9 + n.x * droplet_strength);
    ALPHA = mask * fog_opacity;
}
