// Постоянные повреждения самолёта: копятся за рейс, влияют на управление и стоимость ремонта.
const DEG = Math.PI / 180;

export const DMG_NAMES = {
  tail: 'Хвост (касание) — разгерметизация', podL: 'Левый двигатель — касание гондолой', podR: 'Правый двигатель — касание гондолой',
  nose: 'Носовая стойка', gear: 'Шасси / створки', tireL: 'Левая шина лопнула', tireR: 'Правая шина лопнула',
  flaps: 'Закрылки (перескорость)', wing: 'Крыло (перегрузка)', struct: 'Конструкция (перескорость, флаттер)',
  radome: 'Обтекатель (молния / град)', brakes: 'Тормоза перегреты',
};

export function initDamage(f) {
  f.wreck = { parts: {}, n: 0, k: 0, fire: false }; f.rough = 0; f.roughStage = 0; f.strikes = 0; f.strikeT = -9;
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
  // --- видимые следы полётных повреждений
  const w = f.wreck.parts;
  if (d.tail && !w.tail) smash(f, ['tail'], 0.4);
  if (d.podL && !w.engL) smash(f, ['engL'], 0.4);
  if (d.podR && !w.engR) smash(f, ['engR'], 0.4);
  // --- последствия, действующие всё время
  f.dmgRoll = ((d.wing || 0) * 4 + (d.struct || 0) * 3) * (f._dmgSide || (f._dmgSide = f.rnd() < 0.5 ? -1 : 1));
  // оторванная законцовка/крыло: самолёт валится в сторону повреждения
  f.dmgRoll += ((w.tipR || 0) - (w.tipL || 0)) * 3 + ((w.wingR || 0) - (w.wingL || 0)) * 8;
  if ((w.engL || 0) >= 1) f.eng[0] = 0;
  if ((w.engR || 0) >= 1) f.eng[1] = 0;
  if (d.podL) f.eng[0] = Math.min(f.eng[0], 0.55);
  if (d.podR) f.eng[1] = Math.min(f.eng[1], 0.55);
  if (d.nose && !air && f.v > 3) f.psi += (f._dmgSide || 1) * d.nose * 0.03 * dt * Math.min(1, f.v / 20);
}

export function damageList(f) {
  return (f.dmgLog || []).map(k => DMG_NAMES[k] || k);
}

// ---------- удары и разрушение конструкции ----------
// части самолёта: nose, tail, gear, engL, engR, tipL, tipR, wingL, wingR; уровень <1 — смято, >=1 — оторвано
export function smash(f, parts, k, fire) {
  const w = f.wreck; let changed = false;
  for (const p of parts) { const was = w.parts[p] || 0, lv = Math.min(2, Math.max(was, k)); if (lv > was) { w.parts[p] = lv; changed = true; } }
  if (changed) { w.n++; w.k = k; }
  if (fire && f.fuel > 300) { w.fire = true; f.fx.smoke = Math.max(f.fx.smoke, 0.8); }
}

export const ALL_PARTS = ['nose', 'tail', 'gear', 'engL', 'engR', 'tipL', 'tipR', 'wingL', 'wingR'];

// неспасаемый удар: конец рейса и разрушение указанных частей (пожар — если есть топливо)
export function crash(f, reason, parts = ALL_PARTS, fire = true) {
  smash(f, parts, 1.5, fire);
  f.finish('crash', reason);
}

// пробег по траве / грунту: повреждения копятся от скорости и пройденного пути, а не взрыв сразу
export function roughGround(f, dt) {
  if (f.v < 14) return;
  f.rough += (f.v - 14) * dt * 0.012;
  f.v = Math.max(0, f.v - (0.6 + f.v * 0.008) * dt);
  const stage = f.rough > 6.5 ? 5 : f.rough > 4.5 ? 4 : f.rough > 2.6 ? 3 : f.rough > 1.4 ? 2 : f.rough > 0.5 ? 1 : 0;
  if (stage <= f.roughStage) return;
  f.roughStage = stage;
  if (stage === 1) { const k = f.rnd() < 0.5 ? 'tireL' : 'tireR'; hit(f, k, 1, 'лопнула шина на грунте', 4); setTire(f, k, 1.4); }
  else if (stage === 2) { hit(f, 'nose', 1.4, 'носовая стойка сломана на грунте', 6); smash(f, ['nose'], 0.5); f.fx.slide = Math.max(f.fx.slide || 0, 0.3); f.collapsed = true; }
  else if (stage === 3) { gearCollapse(f, false, 6); smash(f, ['gear'], 1); smash(f, ['engL', 'engR'], 0.6); }
  else if (stage === 4) { smash(f, ['engL', 'engR'], 1); smash(f, [f.rnd() < 0.5 ? 'tipL' : 'tipR'], 1, true); f.msg('ПОЖАР! Двигатели сорваны о грунт'); }
  else if (f.v > 40) crash(f, 'Самолёт разрушился на пересечённой местности за полосой.');
}

// касание препятствия в воздухе: скользящее — повреждения и полёт продолжается, глубокое — катастрофа
export function airStrike(f, building, pen) {
  if (pen > (building ? 7 : 6) || f.vs < -11 || Math.abs(f.phi) > 40 * DEG) {
    crash(f, building ? 'Столкновение со зданием.' : 'Столкновение с землёй: самолёт врезался в гору.'); return false;
  }
  if (f.time - f.strikeT < 2.5) return true;
  f.strikeT = f.time; f.strikes++;
  const side = f.rnd() < 0.5 ? 'L' : 'R';
  if (f.strikes >= 3) { crash(f, 'Самолёт разрушился после повторных ударов о препятствия.'); return false; }
  smash(f, ['tip' + side], building || f.strikes > 1 ? 1.1 : 0.7);
  if (pen > 2.5) { smash(f, ['eng' + side], 1); hit(f, side === 'L' ? 'podL' : 'podR', 1.5, 'двигатель сорван ударом', 8); }
  hit(f, 'wing', 0.8 + f.strikes * 0.2, building ? 'крылом задели здание' : 'крылом задели землю', 8);
  f.v *= 0.92; f.h += pen + 2; f.gamma = Math.max(f.gamma, 0.04); f.phi += (side === 'L' ? -1 : 1) * 0.18;
  f.msg('УДАР! Самолёт повреждён — набирайте высоту!');
  return true;
}

// наезд на здание на земле
export function groundHit(f, what) {
  const v = f.v;
  if (v > 25) { crash(f, 'Столкновение с ' + what + ' на большой скорости.', ['nose', 'wingL', 'wingR', 'engL', 'engR', 'gear']); return; }
  smash(f, ['nose'], v > 10 ? 1 : 0.5);
  if (v > 8) smash(f, [f.rnd() < 0.5 ? 'tipL' : 'tipR'], 0.8);
  hit(f, 'radome', 1, 'удар о ' + what + ': смят нос', 6);
  f.v = 0; f.c.brake = true;
  if (v > 3) f.finish('forced', 'Наезд на ' + what + ': самолёт повреждён, рейс отменён.');
  else f.msg('Вы задели ' + what + '! Нос повреждён');
}

// удар при касании полосы: видимые повреждения по крену, тангажу, сносу и перегрузке
export function touchdownWreck(f, i) {
  const bank = Math.abs(i.phi) / DEG, pitch = i.theta / DEG, crab = Math.abs(i.psiD), s = i.hs;
  const side = i.phi > 0 ? 'R' : 'L';
  if (bank > 8.5) smash(f, ['eng' + side], bank > 16 ? 1.1 : 0.5);
  if (bank > 14) smash(f, ['tip' + side], bank > 19 ? 1.1 : 0.6);
  if (bank > 23) smash(f, ['wing' + side], 1.1, true);
  if (pitch > 11.7) smash(f, ['tail'], i.sink > 3 ? 0.9 : 0.5);
  if (pitch < -1 && i.sink > 2.5) { smash(f, ['nose'], 0.7); hit(f, 'nose', 1.5, 'касание носом вперёд — передняя стойка сломана', 6); }
  if (crab > 16) { hit(f, 'gear', 1.2, 'касание с большим сносом — повреждены стойки', 6); f.fx.gearOne = f.fx.gearOne || (i.psiD > 0 ? 1 : -1); }
  if (s > 5.5) smash(f, ['gear'], s > 6.8 ? 1.1 : 0.6);
  if (s > 7) { smash(f, ['engL', 'engR'], 1); smash(f, ['nose'], 0.6); smash(f, ['tail'], 0.6); }
  if (s > 8.6) { smash(f, [f.rnd() < 0.5 ? 'wingL' : 'wingR'], 1.1, true); smash(f, ['tail'], 1.1); }
}
