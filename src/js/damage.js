// Постоянные повреждения самолёта: копятся за рейс, влияют на управление и стоимость ремонта.
const DEG = Math.PI / 180;

export const DMG_NAMES = {
  tail: 'Хвост (касание) — разгерметизация', podL: 'Левый двигатель — касание гондолой', podR: 'Правый двигатель — касание гондолой',
  nose: 'Носовая стойка', gear: 'Шасси / створки', tireL: 'Левая шина лопнула', tireR: 'Правая шина лопнула',
  flaps: 'Закрылки (перескорость)', wing: 'Крыло (перегрузка)', struct: 'Конструкция (перескорость, флаттер)',
  radome: 'Обтекатель (молния / град)', brakes: 'Тормоза перегреты',
};

export function initDamage(f) {
  f.dmg = {}; f.dmgRoll = 0; f.dmgLog = []; f.dmgScore = 0; f._brakeHeat = 0; f._storm = 0;
}

function setTire(f, k, v) { const n = (k === 'tireL' ? -1 : 1) * v; if (Math.abs(n) > Math.abs(f.fx.tire || 0)) f.fx.tire = n; }

function hit(f, key, val, text, weight) {
  const was = f.dmg[key] || 0;
  if (val <= was) return false;
  f.dmg[key] = Math.min(2, val);
  if (was === 0) { f.dmgLog.push(key); f.dmgScore += 1; f.incident('dmg_' + key, 'ПОВРЕЖДЕНИЕ: ' + text, weight, 9999); }
  return was === 0;
}

// вызывается из touchdown() с параметрами касания
export function touchdownDamage(f, i) {
  const p = f.p;
  if (Math.abs(i.phi) > 5.5 * DEG) {
    const k = i.phi > 0 ? 1 : 0;
    if (hit(f, k ? 'podR' : 'podL', Math.min(1.5, Math.abs(i.phi) / (9 * DEG)), 'крен при касании — задета гондола двигателя №' + (k + 1), 6)) { f.eng[k] = Math.min(f.eng[k], 0.55); f.fx.smoke = Math.max(f.fx.smoke, 0.15); }
  }
  if (i.theta < 0.3 * DEG && i.sink > 1.6) hit(f, 'nose', Math.min(1.5, i.sink / 3), 'жёсткое касание носовой стойкой — шимми, увод на пробеге', 4);
  if (i.sink > 3.0) {
    const sev = (i.sink - 3.0) / 2.4;
    hit(f, 'gear', sev, 'жёсткая посадка, повреждены стойки шасси', 5);
    if (i.sink > 3.8) { const k = f.rnd() < 0.5 ? 'tireL' : 'tireR'; hit(f, k, 1, 'лопнула шина при жёсткой посадке', 5); setTire(f, k, 1.6); }
    if (i.sink > 4.8) f.fx.gearOne = Math.max(f.fx.gearOne, (f.rnd() < 0.5 ? -1 : 1));
  }
  if (Math.abs(i.lat) > 14 && i.v > 55 || Math.abs(i.psiD) > 7) {
    const k = i.psiD > 0 ? 'tireR' : 'tireL';
    if (hit(f, k, 0.8, 'боковая нагрузка при касании — лопнула шина', 4)) setTire(f, k, 1.2);
  }
  const mlw = p.mlw || p.mtow * 0.86 || 0;
  if (mlw && f.mass > mlw * 1.03 && i.sink > 2.2) hit(f, 'gear', 0.6, 'посадка с перевесом — перегруз шасси', 4);
}

// шасси подломилось / посадка на брюхо — полёт продолжается: пробег на фюзеляже, дым, увод
export function gearCollapse(f, belly, sink) {
  hit(f, 'gear', 2, belly ? 'посадка без выпущенного шасси — скольжение на фюзеляже' : 'стойки шасси сломаны при жёсткой посадке (' + sink.toFixed(1) + ' м/с)', 8);
  f.fx.slide = belly ? 1 : 0.55;
  f.fx.gearOne = f.fx.gearOne || (f.rnd() < 0.5 ? -1 : 1) * (belly ? 0.4 : 1);
  f.fx.smoke = Math.max(f.fx.smoke, belly ? 0.7 : 0.45);
  f.collapsed = true;
  for (let k = 0; k < 2; k++) if (belly) { hit(f, k ? 'podR' : 'podL', 1, 'гондола двигателя №' + (k + 1) + ' скребёт по полосе', 5); f.eng[k] = Math.min(f.eng[k], 0.5); }
}

export function updateDamage(f, dt) {
  const p = f.p, c = f.c, d = f.dmg;
  const air = !f.onGround;
  // --- перескорость по числу Маха / скорости
  const m = Math.max(f.mach - (p.cruiseM + 0.045), (f.ias - 175) / 50);
  if (air && m > 0) {
    d.struct = Math.min(2, (d.struct || 0) + m * dt * 0.06);
    if (d.struct > 0.35) hit(f, 'struct', d.struct, 'перескорость — флаттер, повреждена обшивка', 6);
    if (d.struct > 1.2 && !f.done) { f.finish('crash', 'Разрушение конструкции: слишком долгое превышение скорости.'); return; }
  }
  // --- закрылки: превышение ограничения по скорости
  const lim = p.flapLim ? p.flapLim[Math.max(0, Math.min(4, f.flapAct != null ? f.flapAct : c.flaps))] : 999;
  if (air && c.flaps > 0 && f.ias > lim + 6) {
    d.flaps = Math.min(2, (d.flaps || 0) + (f.ias - lim) / 25 * dt * 0.3);
    if (d.flaps > 0.4 && hit(f, 'flaps', d.flaps, 'выпущенные закрылки на слишком большой скорости — заклинило', 5)) f.fx.flapJam = true;
  }
  // --- шасси на большой скорости
  if (air && c.gear && f.ias > (p.gearLim || 128) + 10) {
    d.gear = Math.min(2, (d.gear || 0) + dt * 0.12);
    if (d.gear > 0.6 && hit(f, 'gear', d.gear, 'шасси выпущено на большой скорости — створки повреждены, уборка невозможна', 5)) f.fx.noRetract = true;
  }
  // --- перегрузка
  const n = f.nz || 1;
  if (air && (n > 2.6 || n < -0.6)) {
    d.wing = Math.min(2, (d.wing || 0) + (n > 0 ? n - 2.6 : -0.6 - n) * dt * 0.8);
    if (d.wing > 0.25) hit(f, 'wing', d.wing, 'перегрузка выше допустимой — деформация крыла, самолёт кренит', 6);
    if (n > 4.2 || d.wing > 1.6) { if (!f.done) f.finish('crash', 'Разрушение крыла: недопустимая перегрузка.'); return; }
  }
  // --- хвост: утечка герметичности после взлёта
  if (d.tail && air && f.h > 2500 && !f._tailLeak && !f.ev) { f._tailLeak = true; if (f.startEvent) f.startEvent('decomp'); }
  if (f.dmg.tail === undefined && f.stats && f.stats.tail) hit(f, 'tail', 1, 'касание хвостом — нарушена герметичность', 6);
  // --- гроза: молния и град
  if (air && f.wx && f.wx.rain > 0.7 && f.h > 500) {
    f._storm += dt;
    if (f._storm > 40 && f.rnd() < dt / 900) {
      f._storm = 0;
      if (hit(f, 'radome', 1, 'удар молнии: повреждён обтекатель, сбой приборов', 4) && !f.ev && f.startEvent) f.startEvent(f.rnd() < 0.5 ? 'adc' : 'indic');
    }
  }
  // --- тормоза: перегрев при длинном торможении
  if (!air) {
    if (c.brake && f.v > 5) f._brakeHeat += f.v * f.v * dt * 1.0e-5; else f._brakeHeat = Math.max(0, f._brakeHeat - dt * 0.004);
    if (f._brakeHeat > 0.9 && !d.brakes) { if (hit(f, 'brakes', 1, 'тормоза перегреты — лопнула шина, эффективность упала', 4)) { f.fx.brakeFail = Math.max(f.fx.brakeFail, 1); const k = f.rnd() < 0.5 ? 'tireL' : 'tireR'; hit(f, k, 1, 'лопнула шина от перегрева тормозов', 4); setTire(f, k, 1.2); } }
  }
  // --- последствия, действующие всё время
  f.dmgRoll = ((d.wing || 0) * 4 + (d.struct || 0) * 3) * (f._dmgSide || (f._dmgSide = f.rnd() < 0.5 ? -1 : 1));
  if (d.podL) f.eng[0] = Math.min(f.eng[0], 0.55);
  if (d.podR) f.eng[1] = Math.min(f.eng[1], 0.55);
  if (d.nose && !air && f.v > 3) f.psi += (f._dmgSide || 1) * d.nose * 0.03 * dt * Math.min(1, f.v / 20);
}

export function damageList(f) {
  return (f.dmgLog || []).map(k => DMG_NAMES[k] || k);
}
