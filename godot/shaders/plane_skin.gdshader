shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// Обшивка самолёта: ливрея + лак + швы панелей, заклёпки, грязь/копоть (процедурно, без текстур)
uniform sampler2D livery_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 bmin = vec3(0.0);
uniform vec3 bsize = vec3(1.0);
uniform vec3 ax = vec3(0.0, 0.0, 1.0);   // ось длины модели
uniform float mpu = 1.0;                  // метров в единице модели
uniform float metallic : hint_range(0.0, 1.0) = 0.4;
uniform float roughness : hint_range(0.0, 1.0) = 0.26;
uniform float seam_amount : hint_range(0.0, 1.0) = 0.55;
uniform float dirt_amount : hint_range(0.0, 1.0) = 0.6;
varying vec3 lp;
varying vec3 ln;
void vertex() { lp = VERTEX; ln = NORMAL; }
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec4 paint = texture(livery_tex, UV);
	vec3 rel = lp - bmin;
	float s = dot(rel, ax) * mpu;
	vec3 oh = vec3(1.0, 0.0, 1.0) - ax;
	float lat = (dot(lp, oh) - dot(bmin + bsize * 0.5, oh)) * mpu;
	float up = (lp.y - (bmin.y + bsize.y * 0.5)) * mpu;
	float side = 1.0 - smoothstep(0.55, 0.9, abs(ln.y));
	// по окружности для боков фюзеляжа, по размаху для верха крыла
	float c = mix(lat * 1.0, atan(up, lat) * max(bsize.y * mpu * 0.4, 0.5), side);
	float fw = max(fwidth(s), fwidth(c));
	float fade = 1.0 - smoothstep(0.02, 0.09, fw);
	float sd = abs(fract(s / 2.6 + 0.5) - 0.5) * 2.6;
	float cd = abs(fract(c / 1.5 + 0.5) - 0.5) * 1.5;
	float seam = (1.0 - smoothstep(0.010, 0.026, sd)) + (1.0 - smoothstep(0.010, 0.026, cd)) * 0.6;
	float riv = 1.0 - smoothstep(0.010, 0.020, length(vec2(sd - 0.07, (fract(c / 0.14) - 0.5) * 0.14)));
	// грязь: брюхо и потёки вдоль, копоть ближе к хвосту
	float tail = clamp(dot(rel, ax) / max(dot(bsize, ax), 0.001), 0.0, 1.0);
	float belly = 1.0 - smoothstep(0.02, 0.42, rel.y / max(bsize.y, 0.001));
	float streak = vn(vec2(s * 0.35, c * 1.6)) * 0.6 + vn(vec2(s * 2.0, c * 6.0)) * 0.4;
	float dirt = clamp(belly * 0.55 + streak * 0.22 * (0.4 + tail * 0.6), 0.0, 1.0) * dirt_amount;
	vec3 col = paint.rgb;
	col *= 1.0 - 0.20 * seam * fade * seam_amount;
	col *= 1.0 - 0.28 * riv * fade * seam_amount;
	col = mix(col, col * vec3(0.46, 0.44, 0.40), dirt);
	ALBEDO = col;
	METALLIC = metallic;
	ROUGHNESS = clamp(roughness + dirt * 0.35, 0.0, 1.0);
	CLEARCOAT = 1.0 - dirt * 0.8; CLEARCOAT_ROUGHNESS = 0.08;
}
