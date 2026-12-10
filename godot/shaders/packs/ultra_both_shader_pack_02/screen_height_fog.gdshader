shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

uniform mat4 inv_projection_matrix;
uniform mat4 inv_view_matrix;
uniform vec3 camera_world_position = vec3(0.0);
uniform vec3 fog_color : source_color = vec3(0.68, 0.75, 0.82);
uniform vec3 sun_color : source_color = vec3(1.0, 0.78, 0.56);
uniform float fog_density : hint_range(0.000001, 0.01) = 0.00018;
uniform float fog_height_falloff : hint_range(0.0, 0.2) = 0.025;
uniform float fog_base_height = 0.0;
uniform float fog_start = 250.0;
uniform float fog_max_opacity : hint_range(0.0, 1.0) = 0.88;
uniform float aerial_perspective : hint_range(0.0, 2.0) = 0.65;
uniform float sun_scatter : hint_range(0.0, 1.0) = 0.12;

void fragment() {
    vec2 uv = SCREEN_UV;
    vec3 source = texture(screen_tex, uv).rgb;
    float depth = texture(depth_tex, uv).r;

    vec4 clip = vec4(uv * 2.0 - 1.0, depth, 1.0);
    vec4 view_pos = inv_projection_matrix * clip;
    view_pos.xyz /= max(view_pos.w, 0.00001);
    vec4 world_pos4 = inv_view_matrix * vec4(view_pos.xyz, 1.0);
    vec3 world_pos = world_pos4.xyz / max(world_pos4.w, 0.00001);

    float distance_to_camera = length(world_pos - camera_world_position);
    float height_delta = max(world_pos.y - fog_base_height, 0.0);
    float local_density = fog_density * exp(-height_delta * fog_height_falloff);
    float fog_amount = 1.0 - exp(-max(distance_to_camera - fog_start, 0.0) * local_density);
    fog_amount = clamp(fog_amount * aerial_perspective, 0.0, fog_max_opacity);

    float horizon = pow(1.0 - abs(uv.y - 0.5) * 2.0, 2.0);
    vec3 atmospheric_color = mix(fog_color, sun_color, horizon * sun_scatter);
    COLOR = vec4(mix(source, atmospheric_color, fog_amount), 1.0);
}
