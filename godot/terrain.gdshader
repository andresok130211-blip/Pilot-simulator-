shader_type spatial;
render_mode cull_disabled;
#include "res://terrain_h.gdshaderinc"
uniform sampler2D bio : filter_nearest, repeat_disable;
uniform float dem_unit = 35.0;
uniform float time_of_day = 1.0;
uniform vec3 sun_dir = vec3(0.4, 0.8, 0.3);
uniform vec4 rwy[4];   // lon, lat (центр), курс (рад), длина (м)
uniform vec4 rwy2[4];  // ширина, высота, 0, 0
uniform int rwy_n = 0;
uniform vec4 aps[8];
uniform int ap_n = 0;
uniform vec4 cty[8];   // lon, lat, радиус (м), население
uniform int cty_n = 0;
uniform float night = 0.0;
uniform float wet = 0.0;
uniform int season = 0; // 0 summer, 1 autumn, 2 winter, 3 spring
uniform sampler2D sat_mid : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D sat_near : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 sat_mid_org = vec2(0.0);
uniform float sat_mid_size = 1.0;
uniform vec2 sat_near_org = vec2(0.0);
uniform float sat_near_size = 1.0;
uniform float sat_on = 0.0;
uniform sampler2D det_g : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D det_r : filter_linear_mipmap_anisotropic, repeat_enable;
vec4 sat_sample(vec2 ll){
  float la = radians(clamp(ll.y, -85.0, 85.0));
  vec2 m = vec2((ll.x + 180.0) / 360.0, 0.5 - log(tan(0.78539816 + la * 0.5)) / 6.2831853);
  vec4 r = vec4(0.0);
  vec2 u0 = (m - sat_mid_org) / sat_mid_size;
  if (u0.x > 0.0 && u0.x < 1.0 && u0.y > 0.0 && u0.y < 1.0) { r = texture(sat_mid, u0); r.a *= smoothstep(0.0, 0.04, min(min(u0.x, 1.0 - u0.x), min(u0.y, 1.0 - u0.y))); }
  vec2 u1 = (m - sat_near_org) / sat_near_size;
  if (u1.x > 0.0 && u1.x < 1.0 && u1.y > 0.0 && u1.y < 1.0) {
    vec4 n = texture(sat_near, u1);
    n.a *= smoothstep(0.0, 0.03, min(min(u1.x, 1.0 - u1.x), min(u1.y, 1.0 - u1.y)));
    r = mix(r, n, n.a); r.a = max(r.a, n.a);
  }
  return r;
}
varying float v_fl;
varying vec2 v_ll;
varying vec3 v_world;
varying float v_h;
varying vec3 v_nrm;
void vertex(){
  vec3 v = VERTEX;
  float d = length(v.xz);
  v_ll = ll_of(v);
  float land = land_at(v_ll);
  float fl;
  float h = height_at(v_ll, d, v.xz, fl);
  float k = max(smoothstep(0.3, 0.7, land), 1.0 - smoothstep(0.35, 0.65, fl));
  h *= k;
  v_fl = fl;
  // нормаль по конечным разностям той же функции высоты
  float e = max(12.0, 0.04 * d);
  float f1, f2;
  v_nrm = vec3(0.0, 1.0, 0.0);
  if (d < 45000.0) {
    float hx = height_at(ll_of(v + vec3(e, 0.0, 0.0)), d, v.xz + vec2(e, 0.0), f1) * k;
    float hz = height_at(ll_of(v + vec3(0.0, 0.0, e)), d, v.xz + vec2(0.0, e), f2) * k;
    v_nrm = normalize(vec3(-(hx - h) / e, 1.0, -(hz - h) / e));
  }
  v_h = h;
  VERTEX.y = h - d*d/(2.0*R_E);
  v_world = VERTEX;
  NORMAL = v_nrm;
}
void fragment(){
  float pv = 0.0;
  vec2 uvm = vec2((v_ll.x + 180.0) / 360.0, (90.0 - v_ll.y) / 180.0);
  float cdist = length(VERTEX);
  float cr0 = texture(coast, uvm).r;
  float cl = cr0;
  if (cdist < 25000.0 && cr0 > 0.001 && cr0 < 0.999) cl += (fbm(v_ll * 420.0) - 0.5) * 0.5 * (1.0 - smoothstep(4000.0, 25000.0, cdist));
  float land = max(cl, step(0.5, 1.0 - v_fl));
  if (apt_n > 0) land = max(land, 1.0 - apt_k(v_ll));
  float b = texture(bio, uvm).r * 255.0;
  vec3 col;
  float ground_roughness = 0.96;
  float dist = length(VERTEX);
  float fh = smoothstep(2500.0, 14000.0, dist);   // с расстоянием гасим мелкий шум (против муара)
  float fm = smoothstep(9000.0, 40000.0, dist);
  float n1 = 0.5, n2 = 0.5;
  if (fh < 1.0) { n1 = mix(fbm(v_ll * 900.0), 0.5, fh); n2 = mix(fbm(v_ll * 3200.0), 0.5, fh); }
  vec3 emis = vec3(0.0);
  float sat_a = 0.0;
  if (land < 0.5) {
    col = mix(vec3(0.03, 0.17, 0.30), vec3(0.09, 0.33, 0.45), n2);
    ROUGHNESS = 0.15; SPECULAR = 0.8;
  } else {
    float h = v_h;
    col = vec3(0.40, 0.52, 0.25) + (n1 - 0.5) * vec3(0.16, 0.09, 0.05);
    float field = 0.22;
    if (fh < 1.0) field = mix(smoothstep(0.52, 0.66, fbm(v_ll * 2400.0)), 0.22, fh);
    col = mix(col, vec3(0.65, 0.59, 0.36), field * 0.7);
    float fo = 0.3 * smoothstep(0.3, 0.7, fbm(v_ll * 60.0 + 3.0));
    if (fh < 1.0) fo = mix(smoothstep(0.55, 0.65, fbm(v_ll * 1300.0 + 7.0)), fo, fh);
    float forest = fo * (1.0 - smoothstep(1200.0, 2000.0, h));
    // Крупный шум нужен только на дальнем LOD. Вблизи fm == 0,
    // поэтому не запускаем лишний четырёхоктавный FBM на каждом пикселе.
    if (fm > 0.001) {
      float broad_noise = fbm(v_ll * 40.0);
      col = mix(col, col * (0.82 + 0.36 * broad_noise), fm);
    }
    col = mix(col, vec3(0.15, 0.31, 0.17), forest);
    if (b > 0.5 && b < 1.5) col = mix(col, vec3(0.84, 0.73, 0.52) * (0.9 + 0.2 * n1), 0.9);
    else if (b < 2.5 && b > 1.5) col = mix(col, vec3(0.50, 0.53, 0.41), 0.75);
    else if (b < 3.5 && b > 2.5) col = mix(col, vec3(0.94, 0.96, 0.98), 0.93);
    else if (b < 4.5 && b > 3.5) col = mix(col, vec3(0.26, 0.38, 0.32), 0.6);
    else if (b > 4.5) col = mix(col, vec3(0.89, 0.88, 0.83), 0.9);
    // высота: скалы и снег
    float slope = 1.0 - clamp(v_nrm.y, 0.0, 1.0);
    float rock = max(smoothstep(1400.0, 2600.0, h + (n2 - 0.5) * 500.0), smoothstep(0.22, 0.45, slope) * smoothstep(300.0, 900.0, h));
    col = mix(col, vec3(0.45, 0.42, 0.39), rock);
    float snow = smoothstep(2700.0, 3300.0, h + (n1 - 0.5) * 600.0 - slope * 900.0 - max(0.0, abs(v_ll.y) - 40.0) * 40.0);
    col = mix(col, vec3(0.95, 0.96, 0.98), snow);
    // полярные широты — снег ниже
    float polar = smoothstep(62.0, 72.0, abs(v_ll.y));
    col = mix(col, vec3(0.92, 0.94, 0.96), polar * 0.7);
    // пляж
    col = mix(col, vec3(0.78, 0.72, 0.52), (1.0 - smoothstep(2.0, 14.0, h)) * 0.7);
    // Не читаем спутниковые текстуры, если спутниковый слой отключён
    // (например, на минимальной графике или в офлайн-режиме).
    if (sat_on > 0.5) {
      vec4 sat = sat_sample(v_ll);
      sat_a = sat.a;
      col = mix(col, sat.rgb * 1.05, sat.a * 0.94 * step(0.5, land));
    }
    // реальные текстуры травы и камня: мелкая детализация вблизи
    float dk = 1.0 - smoothstep(1500.0, 16000.0, dist);
    if (dk > 0.0) {
      vec2 tuv = v_ll * 3700.0;
      float tg = texture(det_g, tuv).r * texture(det_g, tuv * 0.113 + 0.37).r * 4.0;
      float tr = texture(det_r, tuv * 0.7).r * texture(det_r, tuv * 0.083 + 0.5).r * 4.0;
      float td = mix(tg, tr, max(rock, snow * 0.5));
      col *= mix(1.0, td, 0.75 * dk * step(0.5, land));
    }
    // Сезонная окраска ландшафта поверх спутниковой подложки и процедурных текстур.
    if (season == 1) {
      float season_noise = fbm(v_ll * 1850.0 + vec2(17.0, 31.0));
      float autumn_patch = smoothstep(0.30, 0.72, season_noise) * (1.0 - smoothstep(0.72, 0.92, season_noise));
      col = mix(col, col * vec3(1.20, 0.91, 0.68), 0.24 * autumn_patch * step(0.5, land));
      col = mix(col, col * vec3(1.06, 0.97, 0.84), 0.08 * step(0.5, land));
    } else if (season == 3) {
      col = mix(col, col * vec3(0.91, 1.10, 0.92), 0.16 * step(0.5, land));
    } else if (season == 2) {
      float polar = smoothstep(42.0, 72.0, abs(v_ll.y));
      float altitude_snow = smoothstep(500.0, 2800.0, v_h);
      float snow_noise = fbm(v_ll * 1250.0 + vec2(9.0, 53.0));
      float snow_cover = smoothstep(0.28, 0.72, snow_noise + 0.22 + polar * 0.28 + altitude_snow * 0.28);
      col = mix(col, vec3(0.84, 0.89, 0.94), snow_cover * 0.76 * step(0.5, land));
    } else {
      col = mix(col, col * vec3(1.02, 1.06, 0.98), 0.04 * step(0.5, land));
    }
    // Дополнительная натуральная детализация поверхности вблизи камеры.
    // Мелкая вариация не заменяет спутниковые снимки, а убирает плоский вид текстуры.
    float near_detail = 1.0 - smoothstep(450.0, 5200.0, dist);
    if (near_detail > 0.001) {
      float grain_a = fbm(v_ll * 5200.0 + vec2(23.0, 7.0));
      float grain_b = fbm(v_ll * 11800.0 + vec2(41.0, 19.0));
      float soil_patch = smoothstep(0.42, 0.68, fbm(v_ll * 680.0 + vec2(5.0, 29.0)));
      float grain = (grain_a - 0.5) * 0.09 + (grain_b - 0.5) * 0.045;
      col *= 1.0 + grain * near_detail;
      col = mix(col, col * vec3(0.88, 0.83, 0.72), soil_patch * near_detail * 0.12);
    }
    // Мягкое затенение крутых склонов подчёркивает настоящий рельеф.
    float ground_slope = 1.0 - clamp(v_nrm.y, 0.0, 1.0);
    float slope_shade = smoothstep(0.12, 0.62, ground_slope);
    col *= 1.0 - slope_shade * 0.10 * (1.0 - smoothstep(1800.0, 18000.0, dist));
    // После дождя земля слегка темнее и менее матовая; ВПП обрабатывается отдельно ниже.
    float soil_wet = wet * (1.0 - smoothstep(1200.0, 14000.0, dist));
    col *= 1.0 - soil_wet * 0.09;
    // Roughness is carried through the city pass below; do not let the
    // generic terrain default overwrite the wet soil response.
    ground_roughness = mix(0.98, 0.72, soil_wet);
    // города: серая застройка, кварталы, ночью — огни
    for (int i = 0; i < 8; i++) {
      if (i >= cty_n) break;
      vec2 dd = mdelta(v_ll, cty[i].xy);
      float rr = cty[i].z;
      float dn = length(dd) / rr;
      if (dn > 1.15) continue;
      float edge = fbm(v_ll * 700.0 + float(i)) * 0.35;
      float dens = clamp((1.0 - dn * dn * 0.85) + edge - 0.18, 0.0, 1.0);
      float urb = smoothstep(0.25, 0.55, dens) * (1.0 - smoothstep(30000.0, 90000.0, dist) * 0.3);
      vec2 cell = dd / 70.0; vec2 ci = floor(cell); vec2 cf = fract(cell);
      float hb = hash(ci + float(i) * 17.0);
      float road = step(cf.x, 0.14) + step(cf.y, 0.14);
      float blk = mix(0.55 + 0.35 * hb, 0.62, fh);
      vec3 ucol = mix(vec3(0.50, 0.49, 0.47), vec3(0.62, 0.60, 0.57), dens) * blk;
      ucol = mix(ucol, vec3(0.25, 0.25, 0.26), clamp(road, 0.0, 1.0) * (1.0 - fh) * 0.8);
      col = mix(col, ucol, urb * (1.0 - sat_a));
      vec2 wc = floor(dd / 9.0);
      float lit = step(0.3, hb) * (1.0 - clamp(road, 0.0, 1.0)) * step(0.45, hash(wc + 3.7)) * (0.6 + 0.4 * hash(wc));
      lit = mix(lit, 0.3, fh);
      emis += vec3(1.0, 0.78, 0.45) * lit * urb * night * mix(1.0, 0.7, fm);
    }
    ROUGHNESS = ground_roughness; SPECULAR = 0.025;
  }

  // ВПП, рулёжные дорожки и перрон (рисуются прямо на земле)
  for (int i = 0; i < 4; i++) {
    if (i >= rwy_n) break;
    vec2 dd = mdelta(v_ll, rwy[i].xy);
    float hd = rwy[i].z; float sh = sin(hd), ch = cos(hd);
    float u = dd.x * sh + dd.y * ch;          // вдоль полосы от центра
    float w = dd.x * ch - dd.y * sh;          // вправо от оси
    float Ln = rwy[i].w * 0.5, Wd = rwy2[i].x * 0.5;
    if (abs(u) > Ln + 250.0 || w < -Wd - 40.0 || w > 300.0) continue;
    float aa = max(fwidth(w), fwidth(u)) * 0.7 + 0.001;
    float ul = u + Ln;                         // от торца
    float nf = 1.0 - smoothstep(0.05, 0.35, aa);
    vec3 asp = vec3(0.25, 0.252, 0.26) * (1.0 + nf * (0.24 * (vnoise(vec2(ul, w) * 0.5) - 0.5) + 0.10 * (vnoise(vec2(ul, w) * 3.0) - 0.5)));
    float tw = step(abs(ul - 0.06 * rwy[i].w - 12.0), 0.0);
    // перрон
    if (ul > rwy[i].w * 0.28 && ul < rwy[i].w * 0.62 && w > 116.0 && w < 235.0) {
      vec2 pq = vec2(ul, w) / 7.5; vec2 pf = fract(pq);
      float seam = (1.0 - smoothstep(0.0, 0.035 + aa * 0.06, min(min(pf.x, 1.0 - pf.x), min(pf.y, 1.0 - pf.y)))) * (1.0 - smoothstep(0.5, 2.0, aa));
      float pn = hashi(ivec2(floor(pq)));
      vec3 conc = vec3(0.50, 0.495, 0.48) * (0.93 + 0.14 * pn) * (0.96 + 0.08 * vnoise(vec2(ul, w) * 0.35));
      float cf = 1.0 - smoothstep(0.05, 0.4, aa); conc = mix(vec3(0.50, 0.495, 0.48), conc, cf);
      conc = mix(conc, conc * 0.62, seam);
      col = conc; pv = 1.0;
    }
    // рулёжная дорожка
    if (ul > -40.0 && ul < rwy[i].w + 40.0 && w > 88.0 && w < 124.0) { col = mix(col, asp * 1.15, 1.0); pv = 1.0; }
    for (int k = 0; k < 3; k++) {
      float cu = rwy[i].w * (k == 0 ? 0.06 : (k == 1 ? 0.5 : 0.93)) + 12.0;
      if (abs(ul - cu) < 18.0 && w > Wd && w < 100.0) { col = mix(col, asp * 1.15, 1.0); pv = 1.0; }
    }
    // обочина и полоса
    if (abs(u) < Ln + 60.0 && abs(w) < Wd + 12.0) col = mix(col, vec3(0.45, 0.46, 0.42), 0.6);
    if (abs(u) < Ln && abs(w) < Wd) {
      col = asp; pv = 1.0;
      float fade = 1.0 - smoothstep(0.6, 3.0, aa);
      float ue0 = min(ul, rwy[i].w - ul);
      float rub = smoothstep(500.0, 150.0, ue0) * smoothstep(1.5, 0.0, abs(abs(w) - 5.5)) * 0.55 + smoothstep(700.0, 100.0, ue0) * smoothstep(3.0, 0.0, abs(w)) * 0.25;
      col *= 1.0 - 0.38 * clamp(rub, 0.0, 1.0);
      float edge = (1.0 - smoothstep(0.0, aa + 0.4, abs(abs(w) - (Wd - 1.5)))) ;
      float cl = 1.0 - smoothstep(0.3, 0.3 + aa, abs(w));
      float dash = smoothstep(0.0, aa / 60.0 + 0.001, fract(ul / 60.0)) * (1.0 - smoothstep(0.5, 0.5 + aa / 60.0 + 0.001, fract(ul / 60.0)));
      float cdash = cl * dash * step(60.0, ul) * step(ul, rwy[i].w - 60.0) * fade;
      float thr = 0.0;
      for (int e = 0; e < 2; e++) {
        float ue = e == 0 ? ul : (rwy[i].w - ul);
        float f3 = fract(w / 3.6 + 0.5);
        float bars = smoothstep(0.2, 0.2 + aa / 3.6 + 0.001, f3) * (1.0 - smoothstep(0.6, 0.6 + aa / 3.6 + 0.001, f3));
        thr = max(thr, bars * step(8.0, ue) * step(ue, 38.0) * step(abs(w), Wd - 3.0) * fade);
        float zone = (1.0 - smoothstep(0.0, aa + 0.3, abs(abs(w) - 9.0) - 1.5)) * fade;
        thr = max(thr, zone * (step(abs(ue - 300.0), 22.0) + step(abs(ue - 450.0), 11.0)));
      }
      edge = edge * (0.4 + 0.6 * fade);
      col = mix(col, vec3(0.92), clamp(max(edge, max(cdash, thr)), 0.0, 1.0));
    }
  }
  if (land > 0.5) NORMAL = normalize((VIEW_MATRIX * vec4(normalize(v_nrm), 0.0)).xyz);
  col *= 1.0 - 0.38 * wet * pv;
  ALBEDO = col;
  if (pv > 0.0) {
    // Damp tarmac remains slightly reflective but avoids a mirror-like mobile highlight.
    ROUGHNESS = mix(0.92, 0.42, wet);
    SPECULAR = mix(0.04, 0.22, wet);
  }
  EMISSION = emis * 1.4;
}
