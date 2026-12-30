// Настоящая схема аэродрома в симуляторе: где асфальт, где здания. Данные считает godot/airport_nav.gd
// в локальных координатах аэродрома (x вдоль рабочей полосы от порога, z вправо).
const CELL = 80;
const boxOf = flat => {
  let a = Infinity, b = Infinity, c = -Infinity, d = -Infinity;
  for (let i = 0; i < flat.length; i += 2) { a = Math.min(a, flat[i]); c = Math.max(c, flat[i]); b = Math.min(b, flat[i + 1]); d = Math.max(d, flat[i + 1]); }
  return { p: flat, a, b, c, d };
};
function inPoly(o, x, z) {
  if (x < o.a || x > o.c || z < o.b || z > o.d) return false;
  const p = o.p; let inside = false;
  for (let i = 0, j = p.length - 2; i < p.length; j = i, i += 2) {
    if ((p[i + 1] > z) !== (p[j + 1] > z) && x < (p[j] - p[i]) * (z - p[i + 1]) / (p[j + 1] - p[i + 1]) + p[i]) inside = !inside;
  }
  return inside;
}
export function prepGround(o) {
  const g = { id: o.id, len: o.len, flip: !!o.flip, dep: o.dep && o.dep.stand ? o.dep : null, arr: o.arr && o.arr.stand ? o.arr : null, seg: o.segs || [], grid: new Map(), aprons: (o.aprons || []).map(boxOf), walls: (o.walls || []).map(boxOf) };
  const s = g.seg;
  for (let k = 0; k < s.length; k += 5) {
    const r = s[k + 4];
    const i0 = Math.floor((Math.min(s[k], s[k + 2]) - r) / CELL), i1 = Math.floor((Math.max(s[k], s[k + 2]) + r) / CELL);
    const j0 = Math.floor((Math.min(s[k + 1], s[k + 3]) - r) / CELL), j1 = Math.floor((Math.max(s[k + 1], s[k + 3]) + r) / CELL);
    for (let i = i0; i <= i1; i++) for (let j = j0; j <= j1; j++) { const key = i * 100003 + j; let c = g.grid.get(key); if (!c) g.grid.set(key, c = []); c.push(k); }
  }
  return g;
}
export function groundPaved(g, x, z) {
  if (x >= -60 && x <= g.len + 60 && Math.abs(z) <= 40) return true;
  const c = g.grid.get(Math.floor(x / CELL) * 100003 + Math.floor(z / CELL)), s = g.seg;
  if (c) for (const k of c) {
    const ax = s[k], az = s[k + 1], dx = s[k + 2] - ax, dz = s[k + 3] - az, l2 = dx * dx + dz * dz;
    const t = l2 > 0 ? Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / l2)) : 0;
    if (Math.hypot(x - ax - t * dx, z - az - t * dz) <= s[k + 4]) return true;
  }
  for (const a of g.aprons) if (inPoly(a, x, z)) return true;
  return false;
}
export function groundInWall(g, x, z) { for (const w of g.walls) if (inPoly(w, x, z)) return true; return false; }
