shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform vec2 ground_off = vec2(0.0);   // смещение в метрах (чтобы облака стояли над землёй)
uniform float cover = 0.5;
uniform float scale = 5000.0;
uniform float lightk = 1.0;
uniform vec3 tint = vec3(1.0);
uniform float fade_range = 140000.0;
uniform int detail_octaves = 4;
uniform float wispy = 0.0;             // 0 — кучевые облака, 1 — тонкие перистые
uniform float density = 1.0;
uniform float storm = 0.0;
uniform vec2 wind_dir = vec2(1.0, 0.0);
uniform float drift_speed = 0.001;
varying vec3 v_w;
float hashi(ivec2 q){ uint h = uint(q.x) * 747796405u + uint(q.y) * 2891336453u; h = ((h >> ((h >> 28u) + 4u)) ^ h) * 277803737u; h = (h >> 22u) ^ h; return float(h & 16777215u) / 16777215.0; }
float hash(vec2 p){ return hashi(ivec2(floor(p + 0.5))); }
float vnoise(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f); ivec2 q = ivec2(i);
  return mix(mix(hashi(q), hashi(q+ivec2(1,0)), f.x), mix(hashi(q+ivec2(0,1)), hashi(q+ivec2(1,1)), f.x), f.y); }
float fbm(vec2 p, int octaves){ float a = 0.5, s = 0.0; for(int i=0;i<4;i++){ if(i >= octaves) break; s += a*vnoise(p); p = p*2.07 + 3.1; a *= 0.5; } return s; }
void vertex(){
  vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
  w.y -= (w.x*w.x + w.z*w.z) / (2.0 * 6371000.0);
  v_w = w;
  VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment(){
  float wispy_k = clamp(wispy, 0.0, 1.0);
  vec2 flow = normalize(wind_dir + vec2(0.0001, 0.0001));
  vec2 p = (v_w.xz + ground_off) / scale - flow * TIME * drift_speed;
  float d = length(v_w.xz - CAMERA_POSITION_WORLD.xz);
  // Снижаем детализацию на дальнем горизонте, сохраняя чёткую структуру рядом с самолётом.
  float far_lod = smoothstep(45000.0, 140000.0, d);
  int lod_octaves = max(2, detail_octaves - int(round(far_lod * 2.0)));
  vec2 warp = vec2(
    fbm(p * 0.55 + vec2(4.1, 9.2), min(lod_octaves, 3)),
    fbm(p * 0.55 + vec2(17.3, 2.8), min(lod_octaves, 3))
  ) - vec2(0.5);
  vec2 q = p + warp * mix(0.24, 0.07, wispy_k);
  float body = fbm(q, lod_octaves);
  // Верхний слой вытягивается вдоль ветра и образует тонкие перистые полосы.
  vec2 streak_uv = vec2(q.x * 0.62 + q.y * 1.9, q.y * 0.18 - q.x * 0.72);
  float streaks = fbm(streak_uv, min(lod_octaves, 3));
  float n = mix(body, streaks, wispy_k);
  float threshold = mix(1.0 - cover, 0.64 - cover * 0.20, wispy_k);
  float edge_width = mix(0.22, 0.15, wispy_k);
  float a = smoothstep(threshold, threshold + edge_width, n);
  a *= 1.0 - smoothstep(fade_range * 0.5, fade_range, d);
  a *= smoothstep(30.0, 350.0, abs(CAMERA_POSITION_WORLD.y - v_w.y));
  float detail = fbm(q * 2.8 + vec2(9.0, 3.0), min(lod_octaves, 2));
  float shade = 0.70 + 0.30 * smoothstep(0.28, 0.86, detail);
  float storm_k = clamp(storm, 0.0, 1.0);
  vec3 storm_tint = mix(vec3(1.0), vec3(0.48, 0.56, 0.68), storm_k * 0.72);
  float silver_edge = 1.0 + pow(clamp(1.0 - a, 0.0, 1.0), 3.0) * (1.0 - storm_k) * 0.06;
  ALBEDO = tint * storm_tint * shade * lightk * silver_edge;
  ALPHA = a * density * mix(0.92, 0.48, wispy_k);
}
