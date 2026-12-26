shader_type spatial;
render_mode cull_disabled;
// Земля аэродрома: цвет вершин * детальная текстура асфальта (две частоты) + мокрое покрытие
uniform sampler2D detail : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D concrete_detail : source_color, repeat_enable, filter_linear_mipmap;
uniform float tile_a = 0.16;
uniform float tile_b = 0.031;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
varying vec2 wp;
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += vec2(dot(p, p + vec2(45.32)));
	return fract(p.x * p.y);
}
float noise21(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
void vertex() { wp = VERTEX.xz; }
void fragment() {
	float a = texture(detail, wp * tile_a).r;
	float b = texture(detail, wp * tile_b + vec2(0.37, 0.61)).r;
	float d = clamp(0.55 + a * 1.5 + (b - 0.2) * 1.2, 0.35, 1.45);
	float average_color = dot(COLOR.rgb, vec3(0.333));
	float chroma = max(max(COLOR.r, COLOR.g), COLOR.b) - min(min(COLOR.r, COLOR.g), COLOR.b);
	float colored_paint = smoothstep(0.15, 0.28, chroma) * smoothstep(0.45, 0.58, average_color);
	float white_paint = smoothstep(0.78, 0.9, average_color) * (1.0 - smoothstep(0.10, 0.2, chroma));
	float paint = max(colored_paint, white_paint);
	d = mix(d, 0.85 + (a - 0.2) * 0.5, paint);
	float apron_mask = smoothstep(0.42, 0.52, COLOR.r) * (1.0 - paint);
	float concrete_a = texture(concrete_detail, wp * tile_a * 0.62).r;
	float concrete_b = texture(concrete_detail, wp * tile_b * 1.4 + vec2(0.23, 0.47)).r;
	float concrete_detail_factor = clamp(0.72 + concrete_a * 0.52 + (concrete_b - 0.2) * 0.32, 0.62, 1.32);
	vec3 asphalt_color = COLOR.rgb * d;
	vec3 concrete_color = COLOR.rgb * concrete_detail_factor;
	vec3 c = mix(asphalt_color, concrete_color, apron_mask);
	float snow_noise = smoothstep(0.34, 0.72, b * 0.65 + a * 0.35);
	float snow_mask = snow_cover * snow_noise * (1.0 - paint * 0.72);
	float puddle_noise = noise21(wp * vec2(0.064, 0.082));
	puddle_noise = puddle_noise * 0.72 + noise21(wp * vec2(0.19, 0.16)) * 0.28;
	float puddle_shape = smoothstep(0.48, 0.69, puddle_noise);
	float puddle_wet = smoothstep(0.18, 0.78, wetness);
	float puddle_mask = puddle_shape * puddle_wet * (1.0 - paint * 0.84) * (1.0 - snow_mask);
	vec3 base_albedo = mix(mix(c, c * 0.55, wetness * (1.0 - paint * 0.5)), vec3(0.78, 0.83, 0.88), snow_mask);
	vec3 puddle_albedo = mix(base_albedo, vec3(0.24, 0.30, 0.34), 0.34);
	ALBEDO = mix(base_albedo, puddle_albedo, puddle_mask * 0.85);
	float base_roughness = mix(mix(0.95 - a * 0.25, 0.12, wetness), 0.82, snow_mask);
	ROUGHNESS = mix(base_roughness, 0.035, puddle_mask);
	METALLIC = puddle_mask * 0.12;
	SPECULAR = mix(mix(0.4, 0.9, wetness), 1.0, puddle_mask);
	float ripple = sin(wp.x * 0.16 + TIME * 1.2) * cos(wp.y * 0.13 - TIME * 0.9);
	NORMAL = normalize(NORMAL + vec3(ripple * 0.018, 0.0, -ripple * 0.014) * puddle_mask);
}
