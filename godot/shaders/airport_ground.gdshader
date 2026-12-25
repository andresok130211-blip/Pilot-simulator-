shader_type spatial;
render_mode cull_disabled;
// Земля аэродрома: цвет вершин * детальная текстура асфальта (две частоты) + мокрое покрытие
uniform sampler2D detail : source_color, repeat_enable, filter_linear_mipmap;
uniform float tile_a = 0.16;
uniform float tile_b = 0.031;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
varying vec2 wp;
void vertex() { wp = VERTEX.xz; }
void fragment() {
	float a = texture(detail, wp * tile_a).r;
	float b = texture(detail, wp * tile_b + vec2(0.37, 0.61)).r;
	float d = clamp(0.55 + a * 1.5 + (b - 0.2) * 1.2, 0.35, 1.45);
	float paint = smoothstep(0.55, 0.85, dot(COLOR.rgb, vec3(0.333)));
	d = mix(d, 0.85 + (a - 0.2) * 0.5, paint);
	vec3 c = COLOR.rgb * d;
	float snow_noise = smoothstep(0.34, 0.72, b * 0.65 + a * 0.35);
	float snow_mask = snow_cover * snow_noise * (1.0 - paint * 0.72);
	ALBEDO = mix(mix(c, c * 0.55, wetness * (1.0 - paint * 0.5)), vec3(0.78, 0.83, 0.88), snow_mask);
	ROUGHNESS = mix(mix(0.95 - a * 0.25, 0.12, wetness), 0.82, snow_mask);
	SPECULAR = mix(0.4, 0.9, wetness);
}
