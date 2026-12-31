shader_type spatial;
// Фасад дома одним материалом: окна, рамы, этажные пояса, витрины первого этажа, свет ночью.
// UV — метры по фасаду (x) и высота (y); UV2 = (стиль, ширина фасада); COLOR = цвет стен, a = зерно дома.

uniform float night = 0.0;

varying flat float v_style;
varying flat float v_len;
varying flat float v_seed;
varying vec2 v_uv;
varying vec3 v_wall;

void vertex() {
	v_uv = UV;
	v_style = UV2.x;
	v_len = UV2.y;
	v_seed = COLOR.a;
	v_wall = pow(COLOR.rgb, vec3(2.2));
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// прямоугольник с мягким краем: половинные размеры half, расстояние d от центра
float box_mask(vec2 d, vec2 half_size, vec2 aa) {
	vec2 m = 1.0 - smoothstep(half_size - aa, half_size + aa, abs(d));
	return m.x * m.y;
}

void fragment() {
	int style = int(v_style + 0.5);
	vec2 uv = v_uv;
	vec2 aa = max(fwidth(uv), vec2(0.001));
	float far = clamp(max(aa.x, aa.y) * 2.2, 0.0, 1.0);   // издалека мелкие детали гасим, чтобы не рябило

	float cell = (style == 0) ? 3.0 : ((style == 1) ? 3.3 : ((style == 2) ? 1.7 : ((style == 3) ? 3.2 : 2.5)));
	float cols = max(1.0, floor((v_len - 0.8) / cell));
	float margin = (v_len - cols * cell) * 0.5;
	float col = floor((uv.x - margin) / cell);
	float in_cols = step(0.0, col) * step(col, cols - 1.0);
	float local_x = (uv.x - margin) - (col + 0.5) * cell;

	float floor_h = 3.2;
	float ground = 1.0 - step(4.2, uv.y);
	float row = floor((uv.y - 4.2) / floor_h);
	float local_y = (uv.y - 4.2) - (row + 0.5) * floor_h;

	vec3 wall = v_wall;
	float grain = hash(floor(uv * 6.0)) - 0.5;
	wall *= 1.0 + grain * 0.10 * (1.0 - far);
	wall *= 0.86 + 0.14 * smoothstep(0.0, 9.0, uv.y);      // мягкое затенение у земли
	if (style == 0) {          // кирпичная кладка
		float course = floor(uv.y / 0.16);
		vec2 b = vec2(fract((uv.x + mod(course, 2.0) * 0.22) / 0.44), fract(uv.y / 0.16));
		float mortar = max(step(b.x, 0.07), step(b.y, 0.16));
		float tone = hash(vec2(floor((uv.x + mod(course, 2.0) * 0.22) / 0.44), course));
		wall *= mix(0.86 + tone * 0.28, 1.0, far);
		wall = mix(wall, vec3(0.42, 0.38, 0.33), mortar * 0.55 * (1.0 - far));
	} else if (style == 3) {   // панельные швы
		float seam = max(1.0 - smoothstep(0.02, 0.04 + aa.x, cell * 0.5 - abs(local_x)), 1.0 - smoothstep(0.02, 0.04 + aa.y, floor_h * 0.5 - abs(local_y)));
		wall *= 1.0 - seam * 0.30 * (1.0 - ground);
	} else if (style == 4) {   // каменные блоки
		float course = floor(uv.y / 0.8);
		vec2 b = vec2(fract((uv.x + mod(course, 2.0) * 0.7) / 1.4), fract(uv.y / 0.8));
		float joint = max(step(b.x, 0.015), step(b.y, 0.03));
		wall *= 1.0 - joint * 0.28 * (1.0 - far);
	}

	vec3 trim = (style == 2) ? vec3(0.02, 0.025, 0.03) : ((style == 4) ? (v_wall * 1.35) : vec3(0.72, 0.70, 0.64));
	vec3 albedo = wall;
	float rough = 0.92;
	float metal = 0.0;
	vec3 glow = vec3(0.0);

	// небо в стёклах: чем острее угол, тем светлее
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 sky_top = mix(vec3(0.20, 0.36, 0.62), vec3(0.008, 0.014, 0.035), night);
	vec3 sky_low = mix(vec3(0.62, 0.72, 0.84), vec3(0.05, 0.07, 0.12), night);

	float win = 0.0;
	float frame = 0.0;
	vec2 id = vec2(col, row) + vec2(v_seed * 91.0, v_seed * 37.0 + float(style));
	vec3 n_world = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	id += floor(vec2(n_world.x * 3.0, n_world.z * 5.0) + 0.5);

	if (style == 2) {          // стеклянный фасад с тонким переплётом
		win = in_cols * box_mask(vec2(local_x, local_y - 0.18), vec2(cell * 0.5 - 0.045, floor_h * 0.5 - 0.42), aa);
		if (ground > 0.5) win = 0.0;
		float spandrel = (1.0 - win) * (1.0 - ground);
		vec3 spandrel_color = mix(v_wall * 0.55, vec3(0.02, 0.025, 0.03), 0.35);
		float mullion = 1.0 - smoothstep(0.02, 0.045 + aa.x, cell * 0.5 - abs(local_x));
		albedo = mix(wall, mix(spandrel_color, vec3(0.45, 0.48, 0.52), mullion), spandrel);
		rough = 0.35;
		metal = 0.2 * spandrel;
	} else {
		vec2 half_w = (style == 0) ? vec2(0.66, 0.92) : ((style == 1) ? vec2(0.70, 0.95) : ((style == 3) ? vec2(0.92, 0.80) : vec2(0.62, 1.12)));
		float present = in_cols * (1.0 - ground);
		vec2 d = vec2(local_x, local_y - 0.05);
		frame = present * box_mask(d, half_w + vec2(0.12), aa);
		win = present * box_mask(d, half_w, aa);
		float mullion = max(1.0 - smoothstep(0.02, 0.035 + aa.x, abs(d.x)), 1.0 - smoothstep(0.02, 0.035 + aa.y, abs(d.y - half_w.y * 0.36)));
		albedo = mix(albedo, trim, frame);
		// подоконник и тень под ним
		float sill = present * box_mask(vec2(d.x, d.y + half_w.y + 0.17), vec2(half_w.x + 0.2, 0.07), aa);
		float shade = present * box_mask(vec2(d.x, d.y + half_w.y + 0.36), vec2(half_w.x + 0.2, 0.12), aa);
		albedo *= 1.0 - shade * 0.35;
		albedo = mix(albedo, trim * 1.05, sill);
		if (style == 1) {      // наличники над окнами
			float head = present * box_mask(vec2(d.x, d.y - half_w.y - 0.25), vec2(half_w.x + 0.22, 0.09), aa);
			albedo = mix(albedo, trim, head);
		}
		win *= 1.0 - mullion * 0.9 * (1.0 - far);
	}

	// первый этаж: витрины с рамами, цоколь и вывесочная полоса
	if (ground > 0.5) {
		float shop_cell = max(cell * (style == 2 ? 2.0 : 1.35), 3.4);
		float shop_cols = max(1.0, floor((v_len - 0.6) / shop_cell));
		float shop_margin = (v_len - shop_cols * shop_cell) * 0.5;
		float sc = floor((uv.x - shop_margin) / shop_cell);
		float sin_cols = step(0.0, sc) * step(sc, shop_cols - 1.0);
		float sx = (uv.x - shop_margin) - (sc + 0.5) * shop_cell;
		vec2 d = vec2(sx, uv.y - 1.85);
		frame = sin_cols * box_mask(d, vec2(shop_cell * 0.5 - 0.28, 1.35), aa);
		win = sin_cols * box_mask(d, vec2(shop_cell * 0.5 - 0.40, 1.22), aa);
		win *= 1.0 - (1.0 - smoothstep(0.025, 0.04 + aa.x, abs(sx))) * (1.0 - far);
		vec3 base = style == 2 ? vec3(0.05, 0.055, 0.065) : mix(v_wall * 0.55, vec3(0.12, 0.115, 0.11), 0.45);
		albedo = mix(base * (1.0 + grain * 0.12), vec3(0.03, 0.03, 0.035), frame);
		float band = box_mask(vec2(0.0, uv.y - 3.65), vec2(1.0, 0.34), vec2(0.001, aa.y));
		float pick = hash(vec2(sc, v_seed * 53.0));
		vec3 sign_color = (pick < 0.25) ? vec3(0.36, 0.03, 0.02) : ((pick < 0.5) ? vec3(0.02, 0.12, 0.08) : ((pick < 0.75) ? vec3(0.02, 0.06, 0.19) : vec3(0.06, 0.05, 0.045)));
		albedo = mix(albedo, sign_color, band * sin_cols);
		float letters = band * box_mask(vec2(sx, uv.y - 3.65), vec2(shop_cell * 0.28, 0.13), aa) * step(0.35, hash(floor(vec2(uv.x / 0.22, sc))));
		albedo = mix(albedo, vec3(0.85, 0.80, 0.62), letters * (1.0 - far));
		glow += sign_color * band * sin_cols * night * 2.2 + vec3(1.0, 0.85, 0.55) * letters * night * 1.6;
		id = vec2(sc * 3.0 + 1.0, -7.0 + v_seed * 29.0);
	}

	if (win > 0.001) {
		float r = hash(id);
		vec3 reflection = mix(sky_low, sky_top, clamp(0.55 + local_y * 0.3, 0.0, 1.0));
		vec3 inside = style == 2 ? v_wall * 0.55 : vec3(0.018, 0.024, 0.032);
		if (r > 0.82 && style != 2) inside = mix(vec3(0.42, 0.38, 0.30), vec3(0.20, 0.26, 0.32), hash(id + 3.0));   // шторы
		vec3 glass = mix(inside, reflection, clamp((style == 2 ? 0.42 : 0.22) + fres * 0.7 + (hash(id + 7.0) - 0.5) * 0.16, 0.0, 1.0));
		albedo = mix(albedo, glass, win);
		rough = mix(rough, 0.10, win);
		metal = mix(metal, 0.25, win);
		float lit = step(ground > 0.5 ? 0.22 : 0.62, hash(id + 11.0));
		vec3 warm = mix(vec3(1.0, 0.62, 0.26), vec3(0.78, 0.86, 1.0), step(0.86, hash(id + 5.0)));
		glow += warm * win * lit * night * (0.55 + hash(id + 2.0) * 0.75);
	}

	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.35;
	EMISSION = glow;
}
