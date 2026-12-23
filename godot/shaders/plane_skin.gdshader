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
// ливрея: области считаются в системе самолёта (x — вбок, y — вверх, z — назад)
uniform vec3 base_col = vec3(1.0);
uniform float liv_on = 0.0;
uniform mat4 m2p = mat4(1.0);
uniform vec4 lm = vec4(0.0, 2.0, -20.0, 40.0);   // y оси фюзеляжа, радиус, z носа, длина
uniform float fin_top = 6.0;
uniform vec4 c_logo = vec4(0.0);
uniform vec3 c_body = vec3(1.0);
uniform vec3 c_belly = vec3(1.0);
uniform vec3 c_tail = vec3(1.0);
uniform vec3 c_stripe = vec3(1.0);
uniform vec4 lv = vec4(-0.4, 0.0, 0.0, 0.0);      // низ окраски (в радиусах), центр полосы, ширина полосы, 1 = красить хвост по конусу
uniform int pattern_mode = 1;
varying vec3 lp;
varying vec3 ln;
void vertex() { lp = VERTEX; ln = NORMAL; }
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec4 paint = texture(livery_tex, UV) * vec4(base_col, 1.0);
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
	if (liv_on > 0.5) {
		vec3 pp = (m2p * vec4(lp, 1.0)).xyz;
		float r = lm.y; float yr = pp.y - lm.x;
		float dxy = length(vec2(pp.x, yr));
		float tz = (lm.z + lm.w) - pp.z;                       // расстояние до хвоста
		float fus = 1.0 - smoothstep(r * 1.08, r * 1.2, dxy);
		fus *= 1.0 - smoothstep(0.88 * lm.w, 0.92 * lm.w, pp.z - lm.z);
		fus *= step(lm.z - 1.0, pp.z);
		vec3 k = vec3(1.0);
		k = mix(k, c_body, fus);
		k = mix(k, c_belly, fus * (1.0 - smoothstep(lv.x * r - 0.12, lv.x * r + 0.12, yr)));
		float sw = lv.z * r;
		float st = fus * (1.0 - smoothstep(sw * 0.5, sw * 0.5 + 0.05, abs(yr - lv.y * r)));
		st *= smoothstep(lm.z + 0.08 * lm.w, lm.z + 0.14 * lm.w, pp.z);
		k = mix(k, c_stripe, st);
		// Четыре заметных фирменных рисунка на бортах.
		float prog = clamp((pp.z - lm.z) / max(lm.w, 0.001), 0.0, 1.0);
		float sidepaint = fus * smoothstep(r * 0.25, r * 0.65, abs(pp.x))
			* (1.0 - smoothstep(r * 0.72, r * 1.02, abs(yr)));
		if (pattern_mode == 1) {
			float sweep_y = -0.42 + 0.92 * prog + 0.07 * sin(prog * PI * 2.0);
			float sweep = 1.0 - smoothstep(0.045, 0.085, abs(yr / max(r, 0.001) - sweep_y));
			k = mix(k, c_stripe, sidepaint * sweep);
			float echo = 1.0 - smoothstep(0.025, 0.05, abs(yr / max(r, 0.001) - (sweep_y - 0.13)));
			k = mix(k, c_tail, sidepaint * echo * 0.48);
		} else if (pattern_mode == 2) {
			float twin_a = 1.0 - smoothstep(0.035, 0.065, abs(yr / max(r, 0.001) - 0.18));
			float twin_b = 1.0 - smoothstep(0.035, 0.065, abs(yr / max(r, 0.001) - 0.34));
			k = mix(k, c_stripe, sidepaint * max(twin_a, twin_b));
		} else if (pattern_mode == 3) {
			float block = smoothstep(0.48, 0.56, prog) * (1.0 - smoothstep(0.84, 0.94, prog));
			float cargo_line = 1.0 - smoothstep(0.035, 0.07, abs(yr / max(r, 0.001) + 0.08));
			k = mix(k, c_tail, sidepaint * block * 0.72);
			k = mix(k, c_stripe, sidepaint * cargo_line);
		} else if (pattern_mode == 4) {
			float nose_block = 1.0 - smoothstep(0.14, 0.27, prog);
			float cheatline = 1.0 - smoothstep(0.045, 0.08, abs(yr / max(r, 0.001) - 0.12));
			k = mix(k, c_tail, sidepaint * nose_block * 0.82);
			k = mix(k, c_stripe, sidepaint * cheatline);
		}
		float fin = step(0.0, tz) * (1.0 - smoothstep(0.17 * lm.w, 0.20 * lm.w, tz)) * smoothstep(r * 0.42, r * 0.55, yr) * (1.0 - smoothstep(r * 0.42, r * 0.6, abs(pp.x)));
		float cone = lv.w * step(0.88 * lm.w, pp.z - lm.z) * (1.0 - smoothstep(r * 1.1, r * 1.3, dxy));
		k = mix(k, c_tail, max(fin, cone));
		float ftr = fin_top - lm.x;
		float fh = max(ftr - r * 0.5, 0.5);
		float ld = length(vec2(tz - 0.085 * lm.w, yr - (r * 0.5 + fh * 0.5)));
		k = mix(k, c_logo.rgb, c_logo.a * fin * (1.0 - smoothstep(fh * 0.26, fh * 0.30, ld)));
		// Небольшие фирменные цветные панели на законцовках крыла.
		// Ограничение по продольной координате не даёт окрашивать горизонтальное оперение.
		float wing_surface = smoothstep(0.65, 0.88, abs(ln.y));
		float wing_span = smoothstep(r * 3.2, r * 4.1, abs(pp.x)) * (1.0 - smoothstep(r * 5.6, r * 6.4, abs(pp.x)));
		float wing_chord = smoothstep(lm.z + 0.30 * lm.w, lm.z + 0.40 * lm.w, pp.z) * (1.0 - smoothstep(lm.z + 0.64 * lm.w, lm.z + 0.74 * lm.w, pp.z));
		float wing_tip = wing_surface * wing_span * wing_chord;
		k = mix(k, c_stripe, wing_tip);
		// Узкая противообледенительная/защитная полоса по передней кромке крыла.
		// Привязана к верхней/нижней поверхности крыла и не затрагивает фюзеляж.
		float wing_leading_zone = smoothstep(lm.z + 0.31 * lm.w, lm.z + 0.36 * lm.w, pp.z)
			* (1.0 - smoothstep(lm.z + 0.39 * lm.w, lm.z + 0.42 * lm.w, pp.z));
		float wing_leading = wing_surface * wing_leading_zone
			* (1.0 - smoothstep(r * 0.9, r * 1.7, abs(pp.x)));
		k = mix(k, c_belly, wing_leading * 0.32);
		// Тонкая контрастная вставка на законцовке, чтобы цветная панель читалась сбоку.
		float tip_edge = wing_surface
			* smoothstep(r * 5.0, r * 5.35, abs(pp.x))
			* (1.0 - smoothstep(r * 5.7, r * 6.0, abs(pp.x)))
			* wing_chord;
		k = mix(k, c_tail, tip_edge * 0.42);
		float cov = max(fus, max(fin, max(cone, max(wing_tip, max(wing_leading, tip_edge)))));
		float sat = max(paint.r, max(paint.g, paint.b)) - min(paint.r, min(paint.g, paint.b));
		float dark = 1.0 - smoothstep(0.05, 0.2, dot(paint.rgb, vec3(0.3, 0.59, 0.11)));
		float win = 1.0 - dark * (1.0 - smoothstep(0.05, 0.16, sat));   // остаются только тёмные нейтральные детали (окна); старые надписи и полосы закрашиваются
		col = mix(col, mix(col * 0.6, k, win), cov);
	}
	col *= 1.0 - 0.20 * seam * fade * seam_amount;
	col *= 1.0 - 0.28 * riv * fade * seam_amount;
	col = mix(col, col * vec3(0.46, 0.44, 0.40), dirt);
	ALBEDO = col;
	METALLIC = metallic;
	ROUGHNESS = clamp(roughness + dirt * 0.35, 0.0, 1.0);
	CLEARCOAT = 1.0 - dirt * 0.8; CLEARCOAT_ROUGHNESS = 0.08;
}
