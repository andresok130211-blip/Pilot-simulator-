shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform sampler2D cloud_shadow_mask : filter_linear_mipmap, repeat_enable;
uniform vec2 world_uv_scale = vec2(0.001, 0.001);
uniform vec2 wind_offset = vec2(0.0, 0.0);
uniform float darkness : hint_range(0.0, 1.0) = 0.28;
uniform float mask_contrast : hint_range(0.1, 4.0) = 1.2;
uniform vec4 shadow_tint : source_color = vec4(0.12, 0.15, 0.19, 1.0);

varying vec3 world_pos;

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    vec2 cloud_uv = world_pos.xz * world_uv_scale + wind_offset;
    float cloud = texture(cloud_shadow_mask, cloud_uv).r;
    cloud = clamp((cloud - 0.5) * mask_contrast + 0.5, 0.0, 1.0);
    ALBEDO = shadow_tint.rgb;
    ALPHA = cloud * darkness * shadow_tint.a;
}
