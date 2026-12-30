import { damageList, smash } from './damage.js';
// Программный интерфейс для Godot: вся логика (sim.js, events.js, data.js) остаётся прежней,
// Godot вызывает эти функции через встроенный JS-движок и рисует результат.
import { AIRPORTS, AP_BY, PLANES, PL_BY, PAX_KG, bearing, distKm, contractsFor, makeContract, makeWeather, metarText, windComp, tripFuel, maxRangeKm, recommendedCruise, fmtRub, frostOn } from './data.js';
import { Flight, DEG, FLAP_NAMES, AIM_OFFSET, glideH, settle, loadInfo } from './sim.js';
import { EVENT_DEFS, EVENT_IDS } from './events.js';
import { toWorld } from './terrain.js';
import { geoCities } from './geo.js';
import { ICAO } from './icao.js';
import { realFlight } from './rwy.js';
import { STORY, STORY_BY, CHAPTERS, SCAM, FINAL_ID, goalOk, payFor, hardOf } from './story.js';

let F = null;
const _w = { x: 0, z: 0 }, _ll = { lat: 0, lon: 0 };
const r1 = v => Math.round(v * 10) / 10;

export function sim_data() {
  return {
    airports: AIRPORTS.map(a => ({ id: a.id, city: a.city, name: a.name, lat: a.lat, lon: a.lon, rwy: a.rwy, elev: a.elev })),
    planes: PLANES.map(p => ({ id: p.id, name: p.name, short: p.short, seats: p.seats, color: p.color, minRwy: p.minRwy, range: Math.round(maxRangeKm(p)) })),
    events: EVENT_IDS.map(id => ({ id, title: EVENT_DEFS[id].title, short: EVENT_DEFS[id].short, desc: EVENT_DEFS[id].desc })),
  };
}
export function sim_routes(planeId, fromId, seed) {
  return contractsFor(PL_BY[planeId], fromId, seed || 1);
}
// Переставить самолёт на реальную стоянку аэропорта до начала руления (стоянку выбирает сцена Godot).
export function sim_set_ground(o) {
  if (typeof o === 'string') {
    try { o = JSON.parse(o); } catch (_) { return false; }
  }
  return !!(F && F.setGround(o));
}
export function sim_route() { return F ? F.routeInfo() : { ver: 0, id: '', pts: [] }; }
export function sim_set_airport_spawn(o) {
  if (typeof o === 'string') {
    try { o = JSON.parse(o); } catch (_) { return false; }
  }
  return !!(F && F.setAirportSpawn(o));
}
// o: { plane, from, to, tod (0..2), wx (0..2 уровень погоды), emerg (0..3), taxi, force: [id], seed }
export function sim_start(o) {
  const p = PL_BY[o.plane], from = AP_BY[o.from], to = AP_BY[o.to];
  let s = (o.seed || 12345) >>> 0;
  const rnd = () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; };
  const c = makeContract(p, from, to, rnd);
  const brg = bearing(from, to);
  const wx = makeWeather(rnd, o.wx == null ? 1 : o.wx, brg, o.season || 0);
  F = new Flight({ rudUse: true,
    rnd, wx, plane: p, from, to, bearing: brg, distM: c.km * 1000, pax: c.pax, fuelKg: Math.min(p.fuelCap, c.fuel + p.burnHr * 0.25), cockpitLevel: save.cockpitLevel == null ? 1 : save.cockpitLevel,
    tod: o.tod || 0, taxi: o.taxi !== false, emerg: o.emerg || 0, force: o.force && o.force.length ? o.force : undefined, drill: !!(o.force && o.force.length),
    assist: { auto: o.auto !== false, config: o.config !== false, hints: true, taxi: !!o.autotaxi }, km: c.km, cg: 0.25,
  });
  F.c.flaps = 2; F.flapAct = 2; F.c.brake = true; F.c.thr = 0;
  const g = F.world.geo, q = { lat: 0, lon: 0 };
  const aps = F.world.map((w, i) => {
    g.ll(w.wx, w.wz, q);
    return { id: w.id, lat: q.lat, lon: q.lon, len: w.len, hd: w.hd, elev: i < 2 || !w.gen ? w.ap.elev : Math.round(F.world.ref(w.wx)), gen: !!w.gen, name: w.ap.name || w.ap.city };
  });
  return { km: c.km, pax: c.pax, fuel: Math.round(F.fuel), brg, from: from.id, to: to.id, aps };
}
export function sim_step(dt) {
  if (!F || F.done) return 1;
  return F.update(dt);
}
// ввод: { stick, roll, thr, t1, t2, split, brake, rev, ... } — прямая запись в органы управления
export function sim_ctl(o) {
  if (!F) return;
  const c = F.c;
  for (const k in o) c[k] = o[k];
  if (o.thr != null && !o.split) { c.t1 = c.t2 = o.thr; c.split = false; }
}
export function sim_bot_runway(o) {
  if (!F) return false;
  F.externalRunway = Object.assign({
    depBusy: false, depLanding: false, depTakeoff: false,
    arrBusy: false, arrLanding: false, arrTakeoff: false,
    depCount: 0, arrCount: 0
  }, o || {});
  return true;
}
export function sim_act(a) {
  if (!F || F.done) return;
  const f = F, c = f.c;
  const poweredSystems = new Set([
    'ap', 'at', 'appr', 'nav1+', 'nav1-', 'fd', 'nav', 'hdgm', 'hdg+', 'hdg-', 'spd+', 'spd-', 'spda', 'altu', 'altd',
    'hyd_green', 'hyd_yellow', 'hyd_yellow_elec', 'hyd_blue', 'hyd_ptu',
    'fuel_pump_left', 'fuel_pump_right', 'fuel_pump_l_fwd', 'fuel_pump_l_aft', 'fuel_pump_r_fwd', 'fuel_pump_r_aft', 'fuel_center_l', 'fuel_center_r',
    'bleed_1', 'bleed_2', 'apu_bleed', 'pack_1', 'pack_2', 'press_auto', 'outflow',
    'press_alt_up', 'press_alt_down', 'press_land_up', 'press_land_down', 'cabin_oxy',
    'anti_engine_1', 'anti_engine_2', 'anti_wing', 'anti_probe', 'window_heat'
  ]);
  if ((poweredSystems.has(a) || a.startsWith('radio:')) && (!f.hasElectricalPower() || !f.elec.avionics)) {
    f.msg('Нет питания авионики. Включите аккумулятор или генератор и авионику.');
    return;
  }
  switch (a) {
    case 'a320_battery': {
      f.toggleAirbusBattery();
      break;
    }
    case 'battery': {
      f.elec.battery = !f.elec.battery;
      if (!f.hasElectricalPower()) f.elec.avionics = false;
      else if (f.cockpitLevel < 2) {
        f.elec.avionics = true;
        Object.assign(f.systems.hyd, { pumpGreen: true, pumpYellow: true, electricPump: true, ptu: true });
        Object.assign(f.systems.fuel, { pumpLF: true, pumpLA: true, pumpRF: true, pumpRA: true, centerL: true, centerR: true });
        Object.assign(f.systems.air, { bleed1: true, bleed2: true, pack1: true, pack2: true, pressAuto: true, outflowOpen: false });
      }
      f.msg('Аккумулятор ' + (f.elec.battery ? 'включён' : 'выключен') + '.');
      break;
    }
    case 'apu': {
      if (f.apu || f.apuRequested) {
        f.apu = false; f.apuRequested = false; f.apuStartT = 0;
        f.elec.apuGen = false;
        f.msg('ВСУ выключена.');
      } else if (!f.elec.battery && !f.elec.externalPower) {
        f.msg('Для запуска ВСУ сначала включите аккумулятор или наземное питание.');
      } else if (f.elec.batteryCharge <= 0 && !f.elec.externalPower) {
        f.msg('АККУМУЛЯТОР РАЗРЯЖЕН — запуск ВСУ невозможен.');
      } else {
        f.apuRequested = true; f.apuStartT = 0;
        f.msg('Запуск ВСУ. Дождитесь выхода на рабочий режим.');
      }
      break;
    }
    case 'apu_gen': {
      if (!f.apu) { f.msg('Сначала запустите ВСУ и дождитесь её готовности.'); break; }
      f.elec.apuGen = !f.elec.apuGen;
      if (f.elec.apuGen && f.cockpitLevel < 2) f.elec.avionics = true;
      if (!f.hasElectricalPower()) f.elec.avionics = false;
      f.msg('Генератор ВСУ ' + (f.elec.apuGen ? 'подключён' : 'отключён') + '.');
      break;
    }
    case 'avionics': {
      if (!f.hasElectricalPower()) { f.msg('Авионику нельзя включить без источника электропитания.'); break; }
      f.elec.avionics = !f.elec.avionics;
      f.msg('Авионика ' + (f.elec.avionics ? 'включена' : 'выключена') + '.');
      break;
    }
    case 'engine_gen_1': case 'engine_gen_2': {
      const index = a === 'engine_gen_1' ? 0 : 1;
      if (f.eng[index] < 0.5) { f.msg('ГЕНЕРАТОР ДВИГАТЕЛЯ ' + (index + 1) + ': сначала запустите двигатель.'); break; }
      const key = index === 0 ? 'engineGen1' : 'engineGen2';
      f.elec[key] = !f.elec[key];
      f.msg('Генератор двигателя ' + (index + 1) + ' ' + (f.elec[key] ? 'подключён' : 'отключён') + '.');
      break;
    }
    case 'rat': {
      if (f.onGround) {
        f.msg('RAT можно выпустить только в полёте.');
      } else if (f.elec.ratDeployed) {
        f.msg('RAT уже выпущена и не убирается в полёте.');
      } else {
        f.elec.ratDeployed = true;
        f.elec.ratSpool = 0;
        f.msg('RAT выпущена вручную. Ожидайте раскрутки аварийного генератора.');
      }
      break;
    }
    case 'external_power': {
      if (!f.onGround || f.v > 0.5) { f.msg('Наземное питание подключается только на неподвижной стоянке.'); break; }
      if (!f.boardServices || !f.boardServices.gpu) { f.msg('Сначала закажите наземное питание GPU.'); break; }
      f.elec.externalPower = !f.elec.externalPower;
      if (f.cockpitLevel < 2 && f.elec.externalPower) f.elec.avionics = true;
      f.msg('Наземное питание GPU ' + (f.elec.externalPower ? 'подключено' : 'отключено') + '.');
      break;
    }
    case 'hyd_green': case 'hyd_yellow': case 'hyd_yellow_elec': case 'hyd_blue': case 'hyd_ptu': {
      const map = { hyd_green: 'pumpGreen', hyd_yellow: 'pumpYellow', hyd_yellow_elec: 'yellowElectricPump', hyd_blue: 'electricPump', hyd_ptu: 'ptu' };
      const key = map[a]; f.systems.hyd[key] = !f.systems.hyd[key];
      f.msg('Гидравлика: ' + ({ hyd_green: 'насос GREEN', hyd_yellow: 'насос YELLOW', hyd_yellow_elec: 'электронасос YELLOW', hyd_blue: 'электронасос BLUE', hyd_ptu: 'PTU' }[a]) + ' ' + (f.systems.hyd[key] ? 'ВКЛ' : 'ВЫКЛ') + '.');
      break;
    }
    case 'fuel_pump_left': case 'fuel_pump_right': {
      const left = a === 'fuel_pump_left';
      const fuel = f.systems.fuel;
      const next = !(left ? (fuel.pumpLF || fuel.pumpLA) : (fuel.pumpRF || fuel.pumpRA));
      if (left) { fuel.pumpLF = next; fuel.pumpLA = next; }
      else { fuel.pumpRF = next; fuel.pumpRA = next; }
      f.msg('Насосы ' + (left ? 'ЛЕВОГО' : 'ПРАВОГО') + ' бака ' + (next ? 'ВКЛ' : 'ВЫКЛ') + '.');
      break;
    }
    case 'fuel_pump_l_fwd': case 'fuel_pump_l_aft': case 'fuel_pump_r_fwd': case 'fuel_pump_r_aft': case 'fuel_center_l': case 'fuel_center_r': {
      const map = { fuel_pump_l_fwd: 'pumpLF', fuel_pump_l_aft: 'pumpLA', fuel_pump_r_fwd: 'pumpRF', fuel_pump_r_aft: 'pumpRA', fuel_center_l: 'centerL', fuel_center_r: 'centerR' };
      const key = map[a]; f.systems.fuel[key] = !f.systems.fuel[key];
      f.msg('Топливный насос ' + a.replaceAll('_', ' ').toUpperCase() + ' ' + (f.systems.fuel[key] ? 'ВКЛ' : 'ВЫКЛ') + '.');
      break;
    }
    case 'bleed_1': case 'bleed_2': case 'apu_bleed': case 'pack_1': case 'pack_2': case 'press_auto': case 'outflow': {
      const map = { bleed_1: 'bleed1', bleed_2: 'bleed2', apu_bleed: 'apuBleed', pack_1: 'pack1', pack_2: 'pack2', press_auto: 'pressAuto', outflow: 'outflowOpen' };
      const key = map[a]; f.systems.air[key] = !f.systems.air[key];
      if (a === 'outflow') f.msg('Выпускной клапан ' + (f.systems.air.outflowOpen ? 'ОТКРЫТ' : 'ЗАКРЫТ') + '.');
      else f.msg('Пневмосистема: ' + a.replaceAll('_', ' ').toUpperCase() + ' ' + (f.systems.air[key] ? 'ВКЛ' : 'ВЫКЛ') + '.');
      break;
    }
    case 'press_alt_up': case 'press_alt_down': {
      f.systems.air.pressTarget = Math.max(500, Math.min(3000, f.systems.air.pressTarget + (a === 'press_alt_up' ? 100 : -100)));
      f.msg('Целевая высота кабины: ' + Math.round(f.systems.air.pressTarget) + ' м.');
      break;
    }
    case 'press_land_up': case 'press_land_down': {
      f.systems.air.landingAlt = Math.max(-300, Math.min(3000, f.systems.air.landingAlt + (a === 'press_land_up' ? 100 : -100)));
      f.msg('Высота аэродрома назначения для наддува: ' + Math.round(f.systems.air.landingAlt) + ' м.');
      break;
    }
    case 'anti_engine_1': case 'anti_engine_2': case 'anti_wing': case 'anti_probe': case 'window_heat': {
      const map = { anti_engine_1: 'engine1', anti_engine_2: 'engine2', anti_wing: 'wing', anti_probe: 'probe', window_heat: 'window' };
      const key = map[a]; f.systems.anti[key] = !f.systems.anti[key];
      f.msg('ПРОТИВООБЛЕДЕНИТЕЛЬНАЯ СИСТЕМА ' + a.replaceAll('_', ' ').toUpperCase() + ' ' + (f.systems.anti[key] ? 'ВКЛ' : 'ВЫКЛ') + '.');
      break;
    }
    case 'gear': f.setGear(!c.gear); break;
    case 'fl-': f.setFlaps(c.flaps - 1); break;
    case 'fl+': f.setFlaps(c.flaps + 1); break;
    case 'brake': c.brake = !c.brake; break;
    case 'ap': if (f.apLock > 0) { f.msg('Автопилот неисправен'); break; } c.apOn = !c.apOn; if (c.apOn) { c.apAlt = Math.max(300, Math.round(f.h / 100) * 100); c.vsHold = false; } else { c.appr = false; c.hdgM = false; c.vsHold = false; } break;
    case 'fd': c.fdOn = !c.fdOn; break;
    case 'at': if (f.atLock > 0) { f.msg('Автомат тяги неисправен'); break; } c.atOn = !c.atOn; break;
    case 'nav1+': case 'nav1-': { const steps = Math.round((Number(c.nav1Freq || 110.30) - 108.10) / 0.05); c.nav1Freq = Math.max(108.10, Math.min(111.95, Math.round((steps + (a === 'nav1+' ? 1 : -1)) * 0.05 * 100 + 10810) / 100)); f.msg('NAV1: ' + c.nav1Freq.toFixed(2) + ' MHz. Учебный канал симулятора.'); break; }
    case 'appr': if (f.apLock > 0) { f.msg('Автопилот неисправен'); break; } if (!c.apOn && !f.onGround) { c.apOn = true; c.atOn = true; } c.appr = !c.appr; if (c.appr) { c.nav = true; c.hdgM = false; c.spdSel = null; c.vsHold = false; } else f.apprCap = false; break;
    case 'altu': c.vsHold = false; c.apAlt = Math.min(f.p.ceiling - 600, c.apAlt + (c.apAlt >= 3000 ? 600 : 300)); break;
    case 'altd': c.vsHold = false; c.apAlt = Math.max(300, c.apAlt - (c.apAlt > 3000 ? 600 : 300)); break;
    case 'vs+': case 'vs-': {
      if (f.apLock > 0 || !c.apOn || f.onGround) { f.msg('V/S доступен в полёте при включённом автопилоте.'); break; }
      if (!c.vsHold) c.vsSel = Math.round((Number(f.vs || 0) * 196.8504) / 100) * 100;
      c.vsSel = Math.max(-3000, Math.min(3000, Number(c.vsSel || 0) + (a === 'vs+' ? 100 : -100)));
      c.vsHold = true;
      if (c.appr || f.apprCap) { c.appr = false; f.apprCap = false; }
      f.msg('Режим V/S: ' + (c.vsSel > 0 ? '+' : '') + Math.round(c.vsSel) + ' ft/min.');
      break;
    }
    case 'rev': if (f.onGround && f.v > 15) { c.rev = !c.rev; if (!c.rev) { c.thr = c.t1 = c.t2 = 0; c.split = false; } } else f.msg('Реверс — только на пробеге'); break;
    case 'xfeed': f.xfeed = !f.xfeed; f.msg('Перекачка топлива: ' + (f.xfeed ? 'межбаковая перекачка включена' : 'выключена')); break;
    case 'abrk': c.abrk = ((c.abrk || 0) + 1) % 4; f.msg('Автоторможение: ' + (c.abrk ? 'режим ' + c.abrk : 'выкл')); break;
    case 'nav': c.nav = !c.nav; if (c.nav) c.hdgM = false; break;
    case 'hdgm': if (!c.apOn) { f.msg('Включите автопилот'); break; } if (c.hdgM) { c.hdgM = false; c.nav = true; } else { c.hdgM = true; c.nav = false; if (c.hdgSel == null) c.hdgSel = Math.round(f.heading / 5) * 5 % 360; } break;
    case 'hdg+': case 'hdg-': if (!c.apOn) { f.msg('Включите автопилот'); break; } if (c.hdgSel == null) c.hdgSel = Math.round(f.heading / 5) * 5 % 360; c.hdgSel = (c.hdgSel + (a === 'hdg+' ? 5 : -5) + 360) % 360; c.hdgM = true; c.nav = false; break;
    case 'spd+': case 'spd-': if (c.spdSel == null) c.spdSel = Math.round(f.ias / 5) * 5; c.spdSel = Math.max(60, Math.min(300, c.spdSel + (a === 'spd+' ? 5 : -5))); c.atOn = f.atLock > 0 ? c.atOn : true; break;
    case 'spda': c.spdSel = c.spdSel == null ? Math.round(f.ias / 5) * 5 : null; break;
    case 'taxi': c.taxiAuto = false; if (f.onGround && f.taxiOps) f.msg('Автоматическое руление отключено. Следуйте по подсказке маршрута самостоятельно.'); break;
    case 'pushback':
      if (!f.onGround || !f.taxiOps || !f.cold || f.startReq || !f.gate.done || f.pushbackDone) { f.msg('Pushback доступен на стоянке до запуска двигателей.'); break; }
      f.pushbackRequested = true; f.tugService = true; f.msg('Буксировщик вызван. Запустите двигатели — машина начнёт толкать самолёт назад.'); break;
    case 'refuel': case 'refuel_full': {
      const stopped = f.onGround && f.v < 0.5 && f.eng.every(x => x < 0.05) && c.thr < 0.02;
      if (!stopped) { f.msg('Заправка доступна только на стоянке при выключенных двигателях.'); break; }
      const capacity = Number(f.p.fuelCap) || f.fuel;
      const amount = Math.max(0, Math.min(a === 'refuel' ? 1000 : capacity, capacity - f.fuel));
      if (amount < 1) { f.msg('Топливные баки уже заполнены.'); break; }
      f.fuel += amount; f.fuel0 += amount; f.tk[0] += amount * 0.35; f.tk[1] += amount * 0.35; f.tk[2] += amount * 0.30; f.updateMass(); f.computeSpeeds();
      f.msg('Заправка завершена: +' + Math.round(amount).toLocaleString('ru-RU') + ' кг.'); break;
    }
    case 'deice': {
      const stopped = f.onGround && f.v < 0.5 && f.eng.every(x => x < 0.05);
      if (!stopped) { f.msg('Противообледенительная обработка доступна только на стоянке с выключенными двигателями.'); break; }
      f.deiced = true; f.frost = 0; f.fx.ice = 0; f.msg('Противообледенительная обработка завершена. Крылья очищены от льда.'); break;
    }
    case 'cabin_oxy': {
      f.systems.air.oxygenOn = !f.systems.air.oxygenOn;
      if (!f.systems.air.oxygenOn) f.systems.air.oxygenDeployed = false;
      f.msg('Кислородная система пассажиров ' + (f.systems.air.oxygenOn ? 'ВКЛ' : 'ВЫКЛ') + '.');
      break;
    }
    case 'start':
      if (f.cold) {
        if (f.startReq) break;
        if (!f.gate.done) { f.msg('Дождитесь окончания обслуживания'); break; }
        if (f.cockpitLevel === 0) {
          // На лёгком уровне питание и подготовка ВСУ автоматические,
          // но сам запуск двигателей всё равно требует нажатия этой кнопки.
          f.elec.battery = true; f.elec.batteryCharge = Math.max(0.5, f.elec.batteryCharge);
          f.apu = true; f.apuRequested = false; f.apuStartT = 8.0;
          f.elec.apuGen = true; f.elec.avionics = true; f.systems.air.apuBleed = true;
          Object.assign(f.systems.hyd, { pumpGreen: true, pumpYellow: true, electricPump: true, ptu: true });
          Object.assign(f.systems.fuel, { pumpLF: true, pumpLA: true, pumpRF: true, pumpRA: true, centerL: true, centerR: true });
          Object.assign(f.systems.air, { bleed1: true, bleed2: true, pack1: true, pack2: true, pressAuto: true, outflowOpen: false });
        } else if (f.cockpitLevel === 1) {
          if (!f.elec.battery) { f.msg('Шаг 1/2: включите аккумулятор.'); break; }
          if (!f.apu) { f.msg('Шаг 2/2: запустите ВСУ и дождитесь её готовности.'); break; }
          f.elec.apuGen = true; f.elec.avionics = true; f.systems.air.apuBleed = true;
        } else {
          if (!f.elec.battery) { f.msg('ПРО: включите аккумулятор.'); break; }
          if (!f.apu) { f.msg('ПРО: запустите ВСУ и дождитесь её готовности.'); break; }
          if (!f.elec.apuGen) { f.msg('ПРО: подключите генератор ВСУ.'); break; }
          if (!f.elec.avionics) { f.msg('ПРО: включите авионику.'); break; }
          if (!f.systems.air.apuBleed) { f.msg('ПРО: откройте подачу воздуха от ВСУ (APU BLEED).'); break; }
          if (!(f.systems.fuel.pumpLF || f.systems.fuel.pumpLA) || !(f.systems.fuel.pumpRF || f.systems.fuel.pumpRA)) { f.msg('ПРО: включите топливные насосы левого и правого баков.'); break; }
          if (!f.systems.hyd.pumpGreen || !f.systems.hyd.pumpYellow) { f.msg('ПРО: включите насосы гидросистем GREEN и YELLOW.'); break; }
          if (!f.systems.air.pack1 || !f.systems.air.pack2 || !f.systems.air.pressAuto) { f.msg('ПРО: включите PACK 1, PACK 2 и автомат наддува.'); break; }
        }
        if (!f.hasElectricalPower() || !f.elec.avionics) { f.msg('Нет питания систем. Проверьте электроснабжение.'); break; }
        f.startReq = true; f.startT = 0; f.msg('Команда запуска принята. Идёт запуск двигателей.');
      } else if (f.onGround && f.v < 2.5 && c.thr < 0.02) {
        f.eng = [0, 0]; f.cold = true; f.startReq = false; f.startT = 0;
        f.elec.engineGen1 = false; f.elec.engineGen2 = false;
        f.elec.apuGen = !!f.apu && f.elec.apuGen;
        if (!f.hasElectricalPower()) f.elec.avionics = false;
        f.c.apOn = false; f.c.atOn = false; f.msg('Двигатели выключены');
      } else f.msg('Выключить двигатели можно только на стоянке при остановленном самолёте и малом газе');
      break;
    case 'warp': { const w = [1, 2, 4, 8, 16, 32, 60, 120]; const i = w.indexOf(c.warp); c.warp = w[(i + 1) % w.length]; if (c.warp > f.allowedWarp()) c.warp = 1; break; }
    case 'ga': f.goAround(); break;
    case 'ext': f.extinguish(); break;
    case 'altgear': f.altGearExt(); break;
    case 'emdesc': f.emergDescent(); break;
    default: if (a.indexOf('radio:') === 0) f.radioReq(a.slice(6)); else if (a.indexOf('ev:') === 0) f.evAction(a.slice(3));
  }
}
export function sim_alts() { return F ? F.altList().slice(0, 5).map((o, i) => ({ i, label: o.label, d: Math.round(o.d), ok: !!o.ok, rel: o.rel })) : []; }
export function sim_divert(i) { if (!F) return false; const o = F.altList().slice(0, 5)[i]; return !!(o && F.divertTo(o.w)); }

function llOf(f, x, z) {
  toWorld(f.tf, x, z, _w); f.world.geo.ll(_w.x, _w.z, _ll); return [_ll.lat, _ll.lon];
}
export function sim_state() {
  const f = F; if (!f) return null;
  const c = f.c, g = f.world.geo, p = llOf(f, f.x, f.yPos);
  toWorld(f.tf, f.x, f.yPos, _w); const ref = f.world.ref(_w.x);
  const rw0 = llOf(f, 0, 0);
  // порог назначения: пока ось не перестроена на настоящую ВПП, берём его прямо из мира
  const dest = f.world.find(w => w.ap === f.toAp) || f.world[1];
  const rw1 = f.arrDone || !f.real ? llOf(f, f.D, 0) : (() => { const q = g.ll(dest.wx, dest.wz, { lat: 0, lon: 0 }); return [q.lat, q.lon]; })();
  const hd1 = Math.round(((f.arrDone ? f.brg + f.tf.a / DEG : dest.hd) % 360 + 360) % 360 * 10) / 10;
  const ev = f.evView();
  return {
    dmg: damageList(f), wreck: f.wreck, t: f.time, done: f.done, res: f.result, td: f.td ? { sink: f.td.sink, onDest: !!f.td.onDest } : null,
    lat: p[0], lon: p[1], hdg: f.heading, alt: f.h + ref, ref: ref, h: f.h, x: f.x, y: f.yPos, D: f.D, dist: f.dist, brg: f.brg,
    psi: f.psi, phi: f.phi, theta: f.theta, gamma: f.gamma, v: f.v, ias: f.ias, vs: f.vs, mach: f.mach,
    push: f.push && !f.push.done ? 1 : 0, xfeed: !!f.xfeed, startReq: !!f.startReq,
    fuelTanks: f.tk.map(value => Math.max(0, Math.round(value))), fuelFlowKgH: Math.max(0, Math.round(f.fuelFlowKgH || 0)),
    elec: { battery: !!f.elec.battery, batteryCharge: Math.round(f.elec.batteryCharge * 100), externalPower: !!f.elec.externalPower, apu: !!f.apu, apuStarting: !!f.apuRequested, apuStartProgress: Math.min(100, Math.round(f.apuStartT / 8 * 100)), apuFuelFlowKgH: Math.round(f.apuFuelFlowKgH || 0), apuFuelUsedKg: Math.round((f.apuFuelUsedKg || 0) * 10) / 10, apuGen: !!f.elec.apuGen, engineGen1: !!f.elec.engineGen1, engineGen2: !!f.elec.engineGen2, avionics: !!f.elec.avionics, dcBus: !!f.elec.dcBus, acBus: !!f.elec.acBus, essentialBus: !!f.elec.essentialBus, emergencyAcBus: !!f.elec.emergencyAcBus, ratDeployed: !!f.elec.ratDeployed, ratReady: !!f.elec.ratReady, ratPowerPct: Number(f.elec.ratPowerPct || 0), ratSpoolProgress: Math.round(Math.min(1, Number(f.elec.ratSpool || 0) / 4) * 100), emergencyPower: !!f.elec.emergencyPower, loadShed: !!f.elec.loadShed, voltage: Math.round(f.elec.voltage), loadUnits: Number(f.elec.loadUnits || 0), loadPct: Number(f.elec.loadPct || 0), available: f.hasElectricalPower() },
    systems: { fuel: Object.assign({}, f.systems.fuel), hyd: Object.assign({}, f.systems.hyd), air: Object.assign({}, f.systems.air), anti: Object.assign({}, f.systems.anti) }, hyd: !!f.hyd, apu: !!f.apu, gear: f.gearPos, flaps: f.flapAct, flapsCmd: c.flaps, flapName: FLAP_NAMES[c.flaps], thr: f.thrAct, eng: f.eng,
    onGround: f.onGround, air: f.airborneOnce, fuel: f.fuel, mass: f.mass, vr: f.vr, v1: f.v1, v2: f.v2,
    c: { stick: c.stick, thr: c.thr, brake: c.brake, rev: c.rev, nav1Freq: Number(c.nav1Freq || 110.30), apOn: c.apOn, fdOn: !!c.fdOn, atOn: c.atOn, apAlt: c.apAlt, vsHold: !!c.vsHold, vsSel: Number(c.vsSel || 0), hdgM: c.hdgM, hdgSel: c.hdgSel, spdSel: c.spdSel, appr: c.appr, nav: c.nav, taxiAuto: c.taxiAuto, gear: c.gear, flaps: c.flaps, warp: c.warp, abrk: c.abrk, roll: c.roll || 0, rud: c.rud || 0, steer: f.steerAng || 0 },
    warnings: [...f.warnings], alerts: [...f.alerts], msgs: f.msgs.slice(-5).map(m => m.text),
    radioMsgs: f.msgs.slice(-6).map(m => ({ t: m.t, text: m.text })), pendingReadback: f.pendingReadback ? { phrase: f.pendingReadback.phrase, kind: f.pendingReadback.kind } : null, crewDialogue: f.crewDialogue ? Object.assign({}, f.crewDialogue, { audit: f.crewAudit(f.crewDialogue.key) }) : null, hint: f.assist.hints && !f.done ? f.hint() : '',
    tut: { cold: !!f.cold, clr: !!f.clrTo, lined: !!f.lined, gate: !!(f.gate && f.gate.done), td: !!f.td, tx: !!f.taxiOps, hold: !!f.hold, vec: !!f.vecLeg, tod: Math.round(f.todDist ? f.todDist() : 0) },
    fx: { turb: f.fx.turb || 0, flash: f.fx.flash || 0, g1: f.fx.gearOne || 0, tire: f.fx.tire || 0, slide: f.fx.slide || 0, deice: f.deiced ? 1 : 0, evac: f.evacOn ? 1 + (f.evacGo ? 2 : 0) + (f.evacMay ? 4 : 0) : 0, icp: f.fx.icp ? { a: f.fx.icp.a, lv: f.fx.icp.lv, hj: f.fx.icp.hj || 0 } : null },
    ev: ev ? { title: ev.title, steps: ev.steps.map(s => ({ t: s.t, done: !!s.done })) } : null, evBtns: f.evBtns().map(b => ({ k: b.k, t: b.t })),
    wx: { dir: f.wx.dir, spd: f.wx.spd, gust: f.wx.gust || 0,
      vis: f.wxNow.visVisual, rain: f.wxNow.rainVisual, temp: f.wxNow.temp, qnh: f.wx.qnh,
      cloud: f.wxNow.cloud, storm: f.wxNow.storm, fog: f.wxNow.fog, snow: f.wxNow.snow,
      snowG: !!f.wx.snowG, season: f.wx.season == null ? (f.wx.winter ? 2 : 0) : f.wx.season },
    ils: (() => { const dd = f.D + AIM_OFFSET - f.x; const tuned = Math.abs(Number(c.nav1Freq || 110.30) - Number(f.ilsFreq || 110.30)) < 0.026; const inRange = !!(!f.onGround && f.dist > 450 && f.dist < 46000 && dd > 0 && f.h < 3200); const active = !!(c.appr && tuned && inRange); const locDevM = active ? Number(f.yPos || 0) : 0; const gsDevM = active ? Number(f.h - glideH(dd)) : 0; const locCaptured = active && Math.abs(locDevM) < 100 && Math.abs(f.psi) < 10 * DEG; const gsCaptured = active && !!f.apprCap; return { available: active, inRange, tuned, source: 'SIMULATED_RUNWAY_GUIDANCE', nav1Freq: Number(c.nav1Freq || 110.30), stationFreq: Number(f.ilsFreq || 110.30), locDevM, gsDevM, locCaptured, gsCaptured, captured: locCaptured && gsCaptured, rangeKm: inRange ? Number(f.dist) / 1000 : null, runwayCourse: inRange ? Number(f.brg + f.tf.a / DEG) : null, signal: !inRange ? 'NO_SIGNAL' : (tuned ? (f.dist < 18000 ? 'STRONG' : 'USABLE') : 'WRONG_FREQUENCY') }; })(),
    rw0: { lat: rw0[0], lon: rw0[1], len: f.fromAp.rwy, id: f.fromAp.id }, rw1: { lat: rw1[0], lon: rw1[1], len: f.toAp.rwy, id: f.toAp.id, hd: hd1 }, rv: f.routeVer,
    tod: f.tod, cs: f.cs, plane: f.p.id, fade: f.fade, fadeText: f.fadeText,
    ground: { gx: f.fr0.gx, taxiZ: f.fr0.tz }, // схема аэродрома для отрисовки
    alts: f.onGround ? [] : f.altList().slice(0, 6).map(o => [Math.round(o.lx), Math.round(o.lz), o.w.gen ? 'ЗАП' : o.w.id, o.ok ? 1 : 0]),
    vec: f.vecLeg ? [Math.round(f.vecT().x), Math.round(f.vecT().y)] : null,
    tcas: f.fx.traffic ? { d: Math.round(Math.max(0, f.fx.traffic.d)), dh: Math.round(f.fx.traffic.dh) } : null,
    hold: !!f.hold, ga: f.ga, trf: f.trf.filter(t => !t.gone).map(t => [Math.round(t.x), Math.round(t.y), Math.round(t.h)]),
  };
}
// положение точки локальной системы (x вдоль оси, z вправо) в широте/долготе — для отрисовки аэродромов
// города (lon,lat,pop) в прямоугольнике вокруг маршрута — для рендера застройки
export function sim_cities(o) { const out = []; for (const c of geoCities()) if (c.lon >= o.lo0 && c.lon <= o.lo1 && c.lat >= o.la0 && c.lat <= o.la1 && c.pop >= 40000) out.push([c.lon, c.lat, c.pop]); return out; }
// рельеф и здания под самолётом (считает Godot): t — высота земли над уровнем моря под самолётом и впереди (1200/2600/4500 м), b — высота крыши здания (0 — нет)
export function sim_terrain(o) { if (F) F.ext = o; }
export function sim_ll(x, z) { return F ? llOf(F, x, z) : null; }
// отладка: поставить самолёт в воздух (для скриншотов и тестов)
export function sim_debug(o) {
  const f = F; if (!f) return;
  if (o.evac) { f.psi = 0; f.yPos = 0; f.x = 600; }
  f.onGround = false; f.airborneOnce = true; f.cold = false; f.eng = [1, 1];
  f.h = o.h; f.v = o.v || 150; f.x = o.xd != null ? f.D + o.xd : o.x != null ? o.x : f.x; f.gearPos = o.gear ? 1 : 0; f.c.gear = !!o.gear; f.theta = o.theta || 0.03; f.c.brake = false;
  f.c.thr = 0.7; f.c.t1 = f.c.t2 = 0.7;
  for (let i = 0; i < 5; i++) f.step(1 / 30);
  if (o.ev && f.startEvent) f.startEvent(o.ev);
  if (o.warp) f.c.warp = o.warp;
  if (o.appr) { f.c.apOn = true; f.c.appr = true; f.c.atOn = true; f.c.nav = true; f.c.flaps = 3; f.c.apAlt = 600; }
  if (o.fx) Object.assign(f.fx, o.fx);
  if (o.y != null) f.yPos = o.y;
  if (o.psi != null) f.psi = o.psi;
  if (o.follow) f.psi = Math.atan2(-f.yPos, Math.max(5000, f.D - f.x));
  if (o.frost) f.frost = 1;
  if (o.deice) f.deiced = true;
  if (o.wreck) { for (const k in o.wreck) smash(f, [k], o.wreck[k], !!o.fire); }
  if (o.evac) { f.onGround = true; f.h = 0; f.v = 0; f.collapsed = true; f.c.thr = f.c.t1 = f.c.t2 = 0; f.c.brake = true; f.warnings.clear(); f._terrWarn = false; f.td = { t: f.time - 5, sink: 6, onDest: false }; }
  if (o.evacGo) { for (let i = 0; i < 30; i++) f.step(1 / 30); f.evAction('eng'); f.evAction('may'); f.evAction('go'); }
  if (o.crash) f.finish('crash', 'Тестовая катастрофа.');
  if (o.ok) { f.td = { sink: o.sink == null ? 1.2 : o.sink }; f.comfort = o.comfort == null ? 90 : o.comfort; f.simTime = Math.max(f.simTime, o.t || 900); if (o.declare) f.declared = true; f.finish('ok', ''); }
  if (o.div) { const l = f.altList(), a = l.find(z => z.ok) || l[0]; if (a) f.divertTo(a.w); }
}

// ======================= карьера (то же, что в main.js, без DOM) =======================
const RANKS = [['Курсант', 0], ['Второй пилот', 500], ['Пилот', 1500], ['Командир', 3500], ['Капитан-инструктор', 7000], ['Легенда авиации', 15000]];
function rankOf(xp) { let i = 0; for (let k = 0; k < RANKS.length; k++) if (xp >= RANKS[k][1]) i = k; const nx = RANKS[i + 1]; return { name: RANKS[i][0], i, next: nx ? nx[0] : null, from: RANKS[i][1], to: nx ? nx[1] : RANKS[i][1], pct: nx ? (xp - RANKS[i][1]) / (nx[1] - RANKS[i][1]) : 1 }; }
const save = { broken: {}, cockpitLevel: 1, money: 12000, serviceStarterFund: false, owned: ['ssj'], plane: 'ssj', loc: 'SVO', flights: 0, landings: 0, bestSink: null, pax: 0, assistAuto: true, assistCfg: true, assistTaxi: true, taxiOps: true, cam: 0, hints: true, sat: true, mode: 0, tod: 'rnd', sound: true, emerg: 2, wxLvl: 1, season: 0, wxMode: 0, wxCloud: 0.48, wxRain: 0.25, wxWind: 0.32, wxGust: 0.2, wxVis: 0.88, wxTemp: 0.52, xp: 0, evOk: 0, evLate: 0, evFail: 0, wear: {}, fuel: {}, nextServices: {}, fatigue: 0, fuelMul: 1, crews: 0, school: {}, daily: {}, top: [], stat: { maxKm: 0, streak: 0, best: 0, min: 0 }, rep: 50, lease: {}, copilot: false, story: { done: {}, final: null } };
let contractCur = null, lastResult = null, applied = false;
const wearOf = id => Math.round(save.wear[id] || 0);
const fleetIds = () => [...save.owned, ...Object.keys(save.lease).filter(k => save.lease[k] > 0 && !save.owned.includes(k))];

const REFUEL_PRICE_PER_KG = 10;
const REFUEL_HANDLING_FEE = 750;
const SERVICE_COSTS = { boarding: 900, baggage: 650, cat: 550, gpu: 350, jet: 700, stairs: 450, tug: 900 };
const SERVICE_LABELS = { boarding: 'Посадка пассажиров', baggage: 'Загрузка багажа', cat: 'Кейтеринг', gpu: 'Наземное питание', jet: 'Телетрап', stairs: 'Автотрап', tug: 'Буксировщик' };
// ремонт и штрафы не забирают этот запас: иначе не на что заказать топливо и посадку, и игра встаёт
const CASH_RESERVE = 60000;
// обработка крыла от льда: ~900 ₽ у SSJ, ~11 500 ₽ у A380 (в одном масштабе с наземными службами)
const deiceCostOf = p => Math.round(p.mtow / 2500) * 50;
const STARTER_SERVICES = { fuel: false, boarding: false, baggage: false, cat: false, gpu: false, jet: false, stairs: false, tug: false };
function tankOf(id) {
  const p = PL_BY[id];
  if (!p) return 0;
  if (!save.fuel || typeof save.fuel !== 'object') save.fuel = {};
  // Миграция старых сохранений: первый запуск с новой системой начинается с полного бака.
  if (save.fuel[id] == null || !Number.isFinite(+save.fuel[id])) save.fuel[id] = p.fuelCap;
  save.fuel[id] = Math.max(0, Math.min(p.fuelCap, Math.round(+save.fuel[id])));
  return save.fuel[id];
}
function pendingServicesOf(id) {
  if (!save.nextServices || typeof save.nextServices !== 'object') save.nextServices = {};
  if (!save.nextServices[id] || typeof save.nextServices[id] !== 'object') save.nextServices[id] = {};
  return save.nextServices[id];
}
function serviceSnapshot(id) {
  const p = PL_BY[id], current = tankOf(id), pending = pendingServicesOf(id);
  const halfTarget = Math.round(p.fuelCap * 0.5), fullTarget = p.fuelCap;
  const priceFor = target => {
    const amount = Math.max(0, target - current);
    return amount > 0 ? Math.round(amount * REFUEL_PRICE_PER_KG) + REFUEL_HANDLING_FEE : 0;
  };
  return {
    plane: id, fuel: current, capacity: p.fuelCap, fuelPercent: Math.round(current / p.fuelCap * 100),
    money: save.money, wear: wearOf(id), maintCost: Math.round(p.value * 0.00012 * wearOf(id)),
    halfTarget, fullTarget, halfCost: priceFor(halfTarget), fullCost: priceFor(fullTarget),
    pending: Object.assign({}, pending), costs: Object.assign({}, SERVICE_COSTS), labels: Object.assign({}, SERVICE_LABELS),
    firstFree: false
  };
}
const etaMin = km => Math.round(km / 760 * 60 + 22);
export function game_load(json) {
  // Обычная прогрессия: самолёты и улучшения открываются штатным игровым путём.
  try { Object.assign(save, JSON.parse(json || '{}')); } catch (e) { }
  save.fuel = save.fuel && typeof save.fuel === 'object' ? save.fuel : {};
  save.nextServices = save.nextServices && typeof save.nextServices === 'object' ? save.nextServices : {};
  // Одноразовый стартовый капитал для старых пустых профилей: после него все услуги платные.
  if (!save.serviceStarterFund) {
    if (Number(save.money || 0) < 4500) save.money = Number(save.money || 0) + 12000;
    save.serviceStarterFund = true;
  }
  for (const id of fleetIds()) tankOf(id);
  save.stat = Object.assign({ maxKm: 0, streak: 0, best: 0, min: 0 }, save.stat || {});
  save.story = Object.assign({ done: {}, final: null }, save.story || {}); if (!save.story.done) save.story.done = {};
  if (!AP_BY[save.loc]) save.loc = 'SVO';
  if (!PL_BY[save.plane] || !fleetIds().includes(save.plane)) save.plane = save.owned[0] || 'ssj';
  return true;
}
export function game_dump() { return save; }
export function game_hub() {
  const ap = AP_BY[save.loc], p = PL_BY[save.plane];
  return { money: save.money, moneyText: fmtRub(save.money), loc: ap.id, city: ap.city, locName: ap.name, plane: p.id, planeName: p.name, short: p.short, flights: save.flights, landings: save.landings, pax: save.pax,
    bestSink: save.bestSink, rank: rankOf(save.xp), xp: save.xp, fatigue: Math.round(save.fatigue || 0), rep: Math.round(save.rep), crews: save.crews || 0, copilot: !!save.copilot, fuelMul: save.fuelMul || 1,
    fuel: tankOf(p.id), fuelCap: p.fuelCap, fuelPercent: Math.round(tankOf(p.id) / p.fuelCap * 100),
    opts: { assistAuto: save.assistAuto, assistCfg: save.assistCfg, taxiOps: save.taxiOps, hints: save.hints, sat: save.sat !== false, sound: save.sound !== false, mode: save.mode || 0, quality: save.quality == null ? 1 : save.quality, driftIdx: save.driftIdx == null ? 1 : save.driftIdx, trackHold: save.trackHold !== false, lefty: !!save.lefty, fakebld: save.fakebld !== false, poi: save.poi || "", emerg: save.emerg, wxLvl: save.wxLvl, tod: save.tod, season: save.season, engVol: save.engVol == null ? 0.8 : save.engVol, atcVol: save.atcVol == null ? 0.8 : save.atcVol, emgVol: save.emgVol == null ? 0.8 : save.emgVol, routePlan: save.routePlan || [], assistTaxi: save.assistTaxi !== false, cockpitLevel: save.cockpitLevel == null ? 1 : save.cockpitLevel, wxMode: save.wxMode == null ? 0 : save.wxMode, wxCloud: save.wxCloud == null ? 0.48 : save.wxCloud, wxRain: save.wxRain == null ? 0.25 : save.wxRain, wxWind: save.wxWind == null ? 0.32 : save.wxWind, wxGust: save.wxGust == null ? 0.2 : save.wxGust, wxVis: save.wxVis == null ? 0.88 : save.wxVis, wxTemp: save.wxTemp == null ? 0.52 : save.wxTemp },
    stat: save.stat, journal: (save.journal || []).slice(0, 40), top: (save.top || []).slice(0, 10), fleet: fleetIds().map(id => ({ id, short: PL_BY[id].short, name: PL_BY[id].name })) };
}
export function game_leg_ok(a, b) { const p = PL_BY[save.plane], A = AP_BY[a], B = AP_BY[b]; if (!A || !B || a === b) return false; const km = distKm(A, B); return km >= 250 && km <= maxRangeKm(p) && A.rwy >= p.minRwy && B.rwy >= p.minRwy; }
export function game_opt(k, v) { save[k] = v; return true; }
// осмотр любого самолёта без покупки: временно подставляем модель, game_view_end возвращает прежний
let viewSaved = null;
export function game_view_plane(id) { if (!PL_BY[id]) return null; if (viewSaved == null) viewSaved = save.plane; save.plane = id; return id; }
export function game_view_end() { if (viewSaved != null) { save.plane = viewSaved; viewSaved = null; } return save.plane; }
export function game_set_plane(id) { if (fleetIds().includes(id)) save.plane = id; return save.plane; }
export function game_rest() { if (save.money >= 40000) { save.money -= 40000; save.fatigue = 0; return true; } return false; }
export function game_contracts() {
  const ap = AP_BY[save.loc], p = PL_BY[save.plane];
  const list = contractsFor(p, ap.id, save.flights * 7919 + ap.id.charCodeAt(0) * 131 + ap.id.charCodeAt(2));
  list.forEach(c => { let h = save.flights * 31; for (const ch of c.to) h = (h * 33 + ch.charCodeAt(0)) % 997; c.dem = 0.8 + (h % 48) / 100; c.revenue = Math.round(c.revenue * c.dem); });
  return { from: ap.id, plane: p.short, range: Math.round(maxRangeKm(p) / 100) * 100, minRwy: p.minRwy, seats: p.seats,
    list: list.map(c => ({ to: c.to, city: AP_BY[c.to].city, name: AP_BY[c.to].name, km: Math.round(c.km), eta: etaMin(c.km), pax: c.pax, revenue: c.revenue, revenueText: fmtRub(c.revenue), fuel: Math.round(c.fuel) })) };
}
export function game_hangar() {
  const cur = save.plane;
  return { money: save.money, rep: Math.round(save.rep), crews: save.crews || 0, crewCost: 400000 + 250000 * (save.crews || 0), copilot: !!save.copilot,
    planes: PLANES.map(p => { const bk = (save.broken || {})[p.id]; const own = save.owned.includes(p.id), lz = (save.lease[p.id] || 0) > 0, w = wearOf(p.id);
      return { broken: bk ? bk.cost : 0, id: p.id, name: p.name, short: p.short, seats: p.seats, range: Math.round(maxRangeKm(p) / 100) * 100, minRwy: p.minRwy, desc: p.desc, price: p.price, lease: Math.round(p.price * 0.12), own, leased: lz, leaseLeft: save.lease[p.id] || 0, wear: w, maint: Math.round(p.value * 0.0003 * w), cur: p.id === cur }; }) };
}
export function game_buy(id) { const p = PL_BY[id]; if (p && !save.owned.includes(id) && save.money >= p.price) { save.money -= p.price; save.owned.push(id); save.plane = id; return true; } return false; }
export function game_lease(id) { const p = PL_BY[id], c = p ? Math.round(p.price * 0.12) : 0; if (p && save.money >= c) { save.money -= c; save.lease[id] = 5; save.plane = id; return true; } return false; }
export function game_crew() { const c = 400000 + 250000 * (save.crews || 0); if ((save.crews || 0) < 5 && save.money >= c) { save.money -= c; save.crews = (save.crews || 0) + 1; return true; } return false; }
export function game_copilot() { save.copilot = !save.copilot; return save.copilot; }
// запуск рейса по контракту (drill — id аварии для тренажёра)
const LESSONS = [
  { id: 'l1', title: '1. Первый рейс с автопилотом', desc: 'Взлёт, набор, автозаход и посадка с помощником. Цель — просто долететь и сесть.', wx: 0, auto: true, config: true, pass: r => r.kind === 'ok' },
  { id: 'l2', title: '2. Ручная посадка', desc: 'Автопилот выключен. Держите глиссаду и выровняйте у земли: касание не жёстче 1,6 м/с.', wx: 0, auto: false, config: true, pass: r => r.kind === 'ok' && r.sink <= 1.6 },
  { id: 'l3', title: '3. Боковой ветер', desc: 'Сложная погода, ручное пилотирование. Сядьте, не жёстче 2,4 м/с.', wx: 2, auto: false, config: true, pass: r => r.kind === 'ok' && r.sink <= 2.4 },
  { id: 'l4', title: '4. Отказ двигателя', desc: 'Откажет двигатель. Выполните действия по чек-листу и сядьте.', wx: 0, auto: true, config: true, force: 'engFail', pass: r => r.kind === 'ok' && r.evOk >= 1 },
  { id: 'l5', title: '5. Заход в тумане', desc: 'Низкая видимость: заход строго по глиссаде и курсу (кнопка ПОСАДКА).', wx: 0, auto: true, config: true, force: 'fog', pass: r => r.kind === 'ok' },
  { id: 'l6', title: '6. Экзамен', desc: 'Сложная погода, без автоматики механизации и без автопилота. Нужны 4★ и выше.', wx: 2, auto: false, config: false, pass: r => r.kind === 'ok' && r.stars >= 4 },
];
let lessonCur = null, dailyKey = null, pend = null, tut = false, storyCur = null, storyPrev = null;
const DEFECTS = [{ t: 'нестабильна работа автопилота', ev: 'apFail' }, { t: 'замечание по генератору №2', ev: 'gen' }, { t: 'след утечки гидравлики', ev: 'hyd' }, { t: 'сомнительные датчики воздушных данных', ev: 'adc' }, { t: 'сбои индикации', ev: 'indic' }];

// Применяет выбранную погодную схему к обычному рейсу, не меняя физику самолёта.
function applyWeatherSettings(wx, brg) {
  const mode = Math.max(0, Math.min(7, Number(save.wxMode) || 0));
  if (mode === 0) return wx;
  wx.dir = Number.isFinite(Number(wx.dir)) ? Number(wx.dir) : (brg || 0);
  wx.storm = false; wx.fog = false; wx.snow = false; wx.snowG = false; wx.winter = false;
  if (mode === 1) {
    Object.assign(wx, { cloud: 0.04, rain: 0, rainD: 0, vis: 10000, visD: 10000, spd: 2.0, gust: 0.5 });
  } else if (mode === 2) {
    Object.assign(wx, { cloud: 0.76, rain: 0, rainD: 0, vis: 9500, visD: 9500, spd: 4.5, gust: 2.0 });
  } else if (mode === 3) {
    Object.assign(wx, { cloud: 0.93, rain: 0.62, rainD: 0.62, vis: 4600, visD: 4600, spd: 8.0, gust: 3.0 });
  } else if (mode === 4) {
    Object.assign(wx, { cloud: 1.0, rain: 0.96, rainD: 0.96, vis: 1350, visD: 1350, spd: 12.0, gust: 8.0, storm: true });
  } else if (mode === 5) {
    Object.assign(wx, { cloud: 0.96, rain: 0.88, rainD: 0.88, vis: 2600, visD: 2600, spd: 8.0, gust: 4.0, snow: true, snowG: true, winter: true, temp: Math.min(Number(wx.temp) || 0, -5) });
  } else if (mode === 6) {
    Object.assign(wx, { cloud: 0.82, rain: 0, rainD: 0, vis: 420, visD: 420, spd: 2.5, gust: 1.0, fog: true });
  } else {
    const val = (key, fallback) => Math.max(0, Math.min(1, Number.isFinite(Number(save[key])) ? Number(save[key]) : fallback));
    wx.cloud = 0.05 + val('wxCloud', 0.48) * 0.95;
    wx.rain = val('wxRain', 0.25); wx.rainD = wx.rain;
    wx.spd = val('wxWind', 0.32) * 25.0; wx.gust = val('wxGust', 0.2) * 15.0;
    wx.vis = 300 + val('wxVis', 0.88) * 9700; wx.visD = wx.vis;
    wx.temp = -20 + val('wxTemp', 0.52) * 55.0;
    wx.fog = wx.vis < 950; wx.snow = wx.temp <= 0 && wx.rain > 0.08;
    wx.snowG = wx.snow; wx.winter = wx.snow;
    wx.storm = wx.rain > 0.84 && wx.cloud > 0.82;
  }
  // Destination weather is deliberately independent, so the atmosphere can
  // evolve gradually during the second half of the route.
  const rnd = Math.random;
  const clamp01 = value => Math.max(0, Math.min(1, value));
  const vary = (value, spread, min, max) => Math.max(min, Math.min(max, value + (rnd() - 0.5) * spread));
  if (mode === 1) {
    wx.cloudD = vary(wx.cloud, 0.18, 0.02, 0.30); wx.rainFxD = 0; wx.visFxD = 10000;
    wx.stormD = false; wx.fogD = false; wx.snowD = false; wx.tempD = wx.temp;
  } else if (mode === 2) {
    wx.cloudD = vary(wx.cloud, 0.56, 0.25, 1.0); wx.rainFxD = rnd() < 0.22 ? 0.2 + rnd() * 0.3 : 0;
    wx.visFxD = 5000 + rnd() * 5000; wx.stormD = false; wx.fogD = wx.visFxD < 1200; wx.snowD = false; wx.tempD = wx.temp + (rnd() - 0.5) * 5;
  } else if (mode === 3) {
    wx.cloudD = vary(wx.cloud, 0.34, 0.58, 1.0); wx.rainFxD = vary(wx.rain, 0.74, 0.08, 1.0);
    wx.visFxD = 1100 + rnd() * 7800; wx.stormD = wx.rainFxD > 0.9 && rnd() < 0.16; wx.fogD = wx.visFxD < 950; wx.snowD = false; wx.tempD = wx.temp + (rnd() - 0.5) * 4;
  } else if (mode === 4) {
    wx.cloudD = vary(wx.cloud, 0.42, 0.72, 1.0); wx.rainFxD = vary(wx.rain, 0.62, 0.34, 1.0);
    wx.visFxD = 650 + rnd() * 5200; wx.stormD = rnd() < 0.72; wx.fogD = wx.visFxD < 950; wx.snowD = false; wx.tempD = wx.temp + (rnd() - 0.5) * 5;
  } else if (mode === 5) {
    wx.cloudD = vary(wx.cloud, 0.46, 0.68, 1.0); wx.rainFxD = vary(wx.rain, 0.54, 0.24, 0.98);
    wx.visFxD = 700 + rnd() * 5700; wx.stormD = false; wx.fogD = wx.visFxD < 950; wx.snowD = true; wx.tempD = Math.min(-2, wx.temp + (rnd() - 0.5) * 6);
  } else if (mode === 6) {
    wx.cloudD = vary(wx.cloud, 0.48, 0.35, 0.96); wx.rainFxD = 0;
    wx.visFxD = 450 + rnd() * 5000; wx.stormD = false; wx.fogD = rnd() < 0.58; if (!wx.fogD) wx.visFxD = Math.max(wx.visFxD, 2400);
    wx.snowD = false; wx.tempD = wx.temp + (rnd() - 0.5) * 4;
  } else if (mode === 7) {
    wx.cloudD = vary(wx.cloud, 0.38, 0.02, 1.0); wx.rainFxD = vary(wx.rain, 0.42, 0, 1);
    wx.visFxD = vary(wx.vis, Math.max(900, wx.vis * 0.75), 300, 10000);
    wx.stormD = wx.rainFxD > 0.84 && wx.cloudD > 0.82; wx.fogD = wx.visFxD < 950;
    wx.tempD = wx.temp + (rnd() - 0.5) * 10;
    wx.snowD = wx.tempD <= 0 && wx.rainFxD > 0.08;
  }
  wx.rainFxD = wx.rainFxD == null ? wx.rainD : wx.rainFxD;
  wx.visFxD = wx.visFxD == null ? wx.visD : wx.visFxD;
  wx.cloudD = wx.cloudD == null ? wx.cloud : clamp01(wx.cloudD);
  wx.stormD = wx.stormD == null ? !!wx.storm : !!wx.stormD;
  wx.fogD = wx.fogD == null ? !!wx.fog : !!wx.fogD;
  wx.snowD = wx.snowD == null ? !!wx.snow : !!wx.snowD;
  wx.tempD = wx.tempD == null ? wx.temp : wx.tempD;
  wx.level = Math.max(1, Number(wx.level) || 1);
  wx.season = wx.winter ? 2 : (wx.season == null ? 0 : wx.season);
  return wx;
}

// предполётная подготовка: опции топлива/центровки/FLEX, V-скорости, замечания по технике
export function game_preflight(to) {
  const from = AP_BY[save.loc], p = PL_BY[save.plane], destination = AP_BY[to];
  if (!from || !p || !destination || !game_leg_ok(from.id, to)) return null;
  // Помимо контрактов из списка разрешаем подготовку для любого выбранного
  // на карте аэропорта, если текущий самолёт может выполнить этот участок.
  let c = game_contracts_raw().find(x => x.to === to) || makeContract(p, from, destination, Math.random);
  const brg = bearing(from, AP_BY[to]), wx = applyWeatherSettings(makeWeather(Math.random, save.wxLvl, brg, save.season), brg);
  const w = wearOf(p.id), n = w >= 85 ? 2 : (w >= 60 && Math.random() < 0.6) || (w >= 40 && Math.random() < 0.25) ? 1 : 0, defects = [];
  while (defects.length < n) { const d = DEFECTS[Math.floor(Math.random() * DEFECTS.length)]; if (!defects.includes(d)) defects.push(d); }
  const tank = tankOf(p.id);
  const required = Math.min(p.fuelCap, Math.round(c.fuel / (1 + 0.8 * (wx.jet || 0) / 230) + p.burnHr * 0.25));
  // Дальний рейс: если топливо для него не помещается по весу, берём меньше пассажиров,
  // иначе «К ЗАПУСКУ» нельзя было бы нажать даже с полными баками.
  const fit = Math.max(0, Math.floor((p.mtow - p.oew - required) / PAX_KG)), offload = Math.max(0, c.pax - fit);
  if (offload) c = Object.assign({}, c, { pax: fit, revenue: Math.round(c.revenue * fit / c.pax) });
  pend = { to, wx, defects, c };
  // Топливо, которое можно загрузить с полной расчётной пассажирской загрузкой,
  // ограничиваем MTOW. Не загруженное в этот рейс топливо остаётся в баке.
  const maxFuelByMass = Math.max(0, Math.floor(p.mtow - p.oew - c.pax * PAX_KG));
  const maxLoadFuel = Math.min(tank, maxFuelByMass);
  const routeFuel = Math.min(maxLoadFuel, required);
  const reserveFuel = Math.min(maxLoadFuel, required + Math.ceil(p.burnHr * 0.5));
  const fuels = [routeFuel, reserveFuel, maxLoadFuel];
  const massBase = p.oew + c.pax * PAX_KG;
  const cgAuto = 0.22 + ((c.km * 7) % 7) / 100, wc = windComp(wx, brg);
  const bk = game_broken(p.id);
  return { offload, pax: c.pax, broken: bk ? bk.cost : 0, plane: p.id, frost: frostOn(wx), deiceCost: deiceCostOf(p), metarDep: wx.level ? metarText(from, wx, 'dep') : '', metarDst: wx.level ? metarText(AP_BY[to], wx, 'dst') : '', head: Math.round(wc.head), cross: Math.round(Math.abs(wc.cross)), vis: Math.min(wx.vis, wx.visD || wx.vis),
    icao: [ICAO[from.id] || '', ICAO[to] || ''],
    fuels, fuelCurrent: tank, fuelCap: p.fuelCap, fuelRequired: required,
    maxLoadFuel, massBase, fuelUnload: Math.max(0, tank - maxLoadFuel), fuelEnough: maxLoadFuel >= required,
    cgs: [0.19, cgAuto, 0.31], flexOk: from.rwy >= p.minRwy * 1.6 && from.elev < 1200, wear: Math.round(w), mtow: p.mtow, defects: defects.map(d => d.t), mtCost: Math.round(p.value * 0.00012 * w),
    loads: fuels.map(f => [0.19, cgAuto, 0.31].map(g => { const li = loadInfo(p, c, f, g); return { mass: li.mass, over: li.over, v1: Math.round(li.v1), vr: Math.round(li.vr), v2: Math.round(li.v2) }; })) };
}

// Точный расчёт массы и V-скоростей для произвольного значения ползунка топлива.
// Значение ограничено реальным остатком и максимально допустимой загрузкой по MTOW.
export function game_preflight_load(fuelKg, cg) {
  const p = PL_BY[save.plane], c = pend && pend.c;
  if (!p || !c) return null;
  const maxByMass = Math.max(0, Math.floor(p.mtow - p.oew - c.pax * PAX_KG));
  const maxFuel = Math.min(tankOf(p.id), maxByMass);
  const fuel = Math.max(0, Math.min(maxFuel, Math.round(Number(fuelKg) || 0)));
  const center = Number.isFinite(Number(cg)) ? Math.max(0.15, Math.min(0.35, Number(cg))) : 0.25;
  const li = loadInfo(p, c, fuel, center);
  return { fuel, mass: li.mass, over: li.over, v1: li.v1, vr: li.vr, v2: li.v2, cg: center, maxFuel };
}

// ремонт конструкции после аварии; если денег не хватает, остаток покрывает страховка
export function game_broken(id) { return (save.broken || {})[id] || null; }
export function game_repair(id) {
  const b = (save.broken || {})[id]; if (!b) return null;
  const paid = Math.min(Math.max(0, save.money - CASH_RESERVE), b.cost); save.money -= paid; delete save.broken[id];
  return { paid, insured: b.cost - paid };
}
// из ангара (с id) — полное ТО выбранного самолёта; из предполётной (без id) — −30% износа текущего
export function game_maint(id) {
  if (id && PL_BY[id]) { const q = PL_BY[id], c = Math.round(q.value * 0.0003 * wearOf(id)); if (save.money < c) return false; save.money -= c; save.wear[id] = 0; return true; }
  const p = PL_BY[save.plane], cst = Math.round(p.value * 0.00012 * wearOf(p.id)); if (save.money < cst) return false; save.money -= cst; save.wear[p.id] = Math.max(0, (save.wear[p.id] || 0) - 30); if (pend) pend.defects = []; return true; }

// Экран наземного обслуживания: заказы применяются к следующему обычному рейсу.
export function game_service_info() { return serviceSnapshot(save.plane); }
export function game_service(action) {
  const id = save.plane, p = PL_BY[id], pending = pendingServicesOf(id);
  action = String(action || '');
  if (action === 'fuel_half' || action === 'fuel_full') {
    const target = action === 'fuel_half' ? Math.round(p.fuelCap * 0.5) : p.fuelCap;
    const amount = Math.max(0, target - tankOf(id));
    if (amount <= 0) return { ok: false, message: 'В баке уже достаточно топлива.', ...serviceSnapshot(id) };
    const cost = Math.round(amount * REFUEL_PRICE_PER_KG) + REFUEL_HANDLING_FEE;
    if (save.money < cost) return { ok: false, message: 'Недостаточно денег для заправки.', ...serviceSnapshot(id) };
    save.money -= cost; save.fuel[id] = target; pending.fuel = true;
    return { ok: true, message: 'Заправка выполнена: +' + amount.toLocaleString('ru-RU') + ' кг.', cost, ...serviceSnapshot(id) };
  }
  if (action === 'maintenance') {
    const cost = Math.round(p.value * 0.00012 * wearOf(id));
    if (wearOf(id) <= 0) return { ok: false, message: 'Техническое обслуживание сейчас не требуется.', ...serviceSnapshot(id) };
    if (save.money < cost) return { ok: false, message: 'Недостаточно денег для технического обслуживания.', ...serviceSnapshot(id) };
    save.money -= cost; save.wear[id] = Math.max(0, wearOf(id) - 30);
    if (pend) pend.defects = [];
    return { ok: true, message: 'ТО выполнено: износ снижен на 30%.', cost, ...serviceSnapshot(id) };
  }
  if (!Object.prototype.hasOwnProperty.call(SERVICE_COSTS, action)) return { ok: false, message: 'Неизвестная услуга.', ...serviceSnapshot(id) };
  if (action === 'boarding' && !pending.jet && !pending.stairs)
    return { ok: false, message: 'Сначала закажите телетрап или автотрап для посадки пассажиров.', ...serviceSnapshot(id) };
  if ((action === 'baggage' || action === 'cat') && !pending.boarding)
    return { ok: false, message: 'Сначала закажите посадку пассажиров.', ...serviceSnapshot(id) };
  if (pending[action]) return { ok: false, message: 'Эта услуга уже заказана на следующий рейс.', ...serviceSnapshot(id) };
  if (action === 'jet' && pending.stairs || action === 'stairs' && pending.jet)
    return { ok: false, message: 'Выберите либо телетрап, либо автотрап.', ...serviceSnapshot(id) };
  const cost = SERVICE_COSTS[action];
  if (save.money < cost) return { ok: false, message: 'Недостаточно денег для услуги «' + SERVICE_LABELS[action] + '».', ...serviceSnapshot(id) };
  save.money -= cost; pending[action] = true;
  return { ok: true, message: 'Заказано: ' + SERVICE_LABELS[action] + '.', cost, ...serviceSnapshot(id) };
}
export function game_tut() { return { done: !!save.school.t1 }; }
export function game_lessons() { return LESSONS.map(l => ({ id: l.id, title: l.title, desc: l.desc, done: !!save.school[l.id] })); }
export function game_daily_info() { const k = dailyInfo(); return { key: k.key, best: save.daily[k.key] == null ? null : save.daily[k.key], days: Object.keys(save.daily).sort().reverse().slice(0, 7).map(d => [d, save.daily[d]]) }; }
function dailyInfo() {
  const d = new Date(), key = d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0');
  let h = 2166136261; for (const ch of key + save.plane) h = Math.imul(h ^ ch.charCodeAt(0), 16777619) >>> 0;
  return { key, h };
}
function mkRnd(h) { let a = h; return () => { a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
export function game_begin(to, drill, kind, id, pf) {
  if (storyPrev != null) { save.plane = storyPrev; storyPrev = null; }
  storyCur = null;
  let from = AP_BY[save.loc], p = PL_BY[save.plane];
  let c, wx, o = {}; lessonCur = null; dailyKey = null; tut = kind === 'tutorial';
  const brgTo = c2 => bearing(from, AP_BY[c2.to]);
  if (kind === 'lesson') {
    lessonCur = LESSONS.find(l => l.id === id); drill = lessonCur.force || 'none';
    const list = contractsFor(p, from.id, 777 + from.id.charCodeAt(0)); c = list.find(x => x.km >= 300) || list[list.length - 1]; if (!c) return null;
    wx = makeWeather(Math.random, lessonCur.wx, brgTo(c), 1);
  } else if (kind === 'story') {
    const m = STORY_BY[+id]; if (!m || !storyOpen(m.id)) return null;
    if (m.id === FINAL_ID && save.story.final && save.story.final !== 'safe') return null;
    storyCur = m; storyPrev = save.plane; save.plane = m.pl; p = PL_BY[m.pl]; from = AP_BY[m.a];
    const dst = AP_BY[m.b]; c = makeContract(p, from, dst, () => 1);
    c.pax = Math.max(10, Math.min(c.pax, Math.round(p.seats * (m.o.load || 0.8))));
    wx = makeWeather(Math.random, m.o.wx, bearing(from, dst), m.o.season || 1);
    o = { tod: m.o.tod || 0, fuel: m.o.air ? Math.min(p.fuelCap, Math.round(p.burnHr * (m.o.air.d / 700 + 0.7))) : Math.min(p.fuelCap, Math.round(c.fuel + p.burnHr * 0.25)), extraEv: [], air: m.o.air || null };
  } else if (kind === 'tutorial') {
    const list = contractsFor(p, from.id, 777 + from.id.charCodeAt(0)); c = list.find(x => x.km >= 300) || list[list.length - 1]; if (!c) return null;
    wx = makeWeather(Math.random, 0, brgTo(c), 1); o = { tod: 1 };
  } else if (kind === 'daily') {
    const di = dailyInfo(), rnd = mkRnd(di.h), list = contractsFor(p, from.id, di.h % 100000); if (!list.length) return null;
    c = list[di.h % list.length]; wx = makeWeather(rnd, 2, brgTo(c), 1 + (di.h % 2));
    dailyKey = di.key; o = { tod: di.h % 3, rnd, fuel: Math.min(p.fuelCap, Math.round(c.fuel + p.burnHr * 0.5)) };
  } else if (drill) {
    const list = contractsFor(p, from.id, 777 + from.id.charCodeAt(0)); c = list.find(x => x.km >= 500) || list[list.length - 1]; if (!c) return null;
    wx = makeWeather(Math.random, 0, brgTo(c), save.season);
  } else {
    const destination = AP_BY[to];
    c = (pend && pend.to === to && pend.c) ? pend.c : game_contracts_raw().find(x => x.to === to);
    if (!c && from && p && destination && game_leg_ok(from.id, to))
      c = makeContract(p, from, destination, Math.random);
    if (!c) return null;
    wx = pend && pend.to === to ? pend.wx : makeWeather(Math.random, save.wxLvl, brgTo(c), save.season);
    if (pf) o = { cg: pf.cg, flex: !!pf.flex, extraEv: (pend ? pend.defects : []).map(d => d.ev) };
    // На рейс можно загрузить меньше, чем лежит в баке: не загруженный остаток
    // остаётся в баке и возвращается в сохранение после завершения или отмены рейса.
    const tank = tankOf(p.id);
    const requestedFuel = pf && Number.isFinite(+pf.fuel) ? Math.round(+pf.fuel) : tank;
    const maxFuelByMass = Math.max(0, Math.floor(p.mtow - p.oew - c.pax * PAX_KG));
    o.fuel = Math.max(0, Math.min(tank, maxFuelByMass, requestedFuel));
    o.unloadedFuel = Math.max(0, tank - o.fuel);
    const pending = pendingServicesOf(p.id);
    o.services = Object.assign({}, STARTER_SERVICES, pending);
    save.nextServices[p.id] = {};
    if (pf && frostOn(wx)) {   // зимой крыло надо обработать до вылета
      if (pf.deice) { save.money -= Math.min(save.money, deiceCostOf(p)); o.deiced = true; }
      else o.frost = true;
    }
    pend = null;
  }
  const to2o = AP_BY[c.to], rf = realFlight(from, to2o, wx.dir);   // настоящие курсы полос во всех режимах: иначе схема аэропорта лежит поперёк
  const to2 = rf ? rf.to : to2o, from2 = rf ? rf.from : from, brg = rf ? rf.bearing : bearing(from, to2o);
  const tod = o.tod != null ? o.tod : save.tod === 'rnd' ? [0, 0, 0, 1, 2][Math.floor(Math.random() * 5)] : +save.tod;
  const emerg = (drill || tut || storyCur) ? 0 : (save.emerg && (wearOf(p.id) >= 60 || (save.fatigue || 0) >= 60) ? Math.min(3, save.emerg + 1) : save.emerg);
  contractCur = c; lastResult = null; applied = false;
  F = new Flight({ rudUse: true, rnd: o.rnd || Math.random, wx, plane: p, from: from2, to: to2, bearing: brg, distM: rf ? rf.distM : c.km * 1000, hd0: rf ? rf.hd0 : null, hd1: rf ? rf.hd1 : null, pax: c.pax, fuelKg: o.fuel != null ? o.fuel : Math.min(p.fuelCap, c.fuel + ((save.emerg || drill) ? p.burnHr * 0.25 : 0)),
    driftK: [1, 0.5, 0.15, 0][save.driftIdx == null ? 1 : save.driftIdx], trackHold: save.trackHold !== false, cold: !drill && !lessonCur && !o.air, flex: !!o.flex, cg: o.cg || 0.25, extraEv: o.extraEv, frost: !!o.frost, deiced: !!o.deiced, emerg, taxi: drill ? false : true, drill: !!drill, force: drill ? [drill] : undefined,
    copilot: save.copilot, fatigue: storyCur ? 0 : (save.fatigue || 0), assist: { auto: drill ? true : (save.mode ? false : save.assistAuto), config: drill ? true : (save.mode > 1 ? false : save.assistCfg), hints: save.mode > 1 ? false : save.hints, taxi: save.mode > 1 ? false : save.assistTaxi }, tugService: !(!drill && !lessonCur && !storyCur && kind !== 'daily' && !tut) || !!(o.services && o.services.tug), cockpitLevel: Math.max(0, Math.min(2, Math.round(Number(save.cockpitLevel) || 0))), tod, recAlt: recommendedCruise(c.km) });
  F.unloadedFuel = Math.max(0, Number(o.unloadedFuel) || 0);
  const flightServices = o.services || Object.assign({}, STARTER_SERVICES);
  F.serviceOrdersApplied = !drill && !lessonCur && !storyCur && kind !== 'daily' && !tut;
  F.boardServices = Object.assign({}, flightServices);
  if (F.serviceOrdersApplied) {
    if (!flightServices.boarding) { F.pax = 0; F.payload = 0; c = Object.assign({}, c, { pax: 0, revenue: 0 }); contractCur = c; }
    else if (!flightServices.baggage) F.payload = F.pax * 75;
    F.updateMass();
    if (!flightServices.cat) F.comfort = Math.min(F.comfort, 72);
  }
  if (F.cold) { F.gate.done = true; F.gate.board = F.gate.fuel = F.gate.bags = 1; }
  if (lessonCur) { F.assist.auto = lessonCur.auto; F.assist.config = lessonCur.config; }
  if (storyCur && storyCur.id === FINAL_ID && !save.story.final) F.scamOn = true;
  if (storyCur) { if (storyCur.o.manual) F.assist.auto = false; if (storyCur.o.noCfg) F.assist.config = false; }
  F.daily = dailyKey;
  F.flaps0 = 2; F.c.flaps = 2; F.flapAct = 2; F.c.brake = true; F.c.thr = 0;
  if (storyCur && storyCur.o.air) {   // миссия стартует в воздухе; при любом отказе автопилот и автомат тяги заблокированы
    const a = storyCur.o.air, evs = storyCur.o.ev || [];
    F.startAir({ dist: a.d * 1000, h: a.h, v: a.v, flaps: a.fl, gear: !!a.g, thr: a.thr, schedule: evs.map(q => ({ id: q[0], t: q[1] })) });
    if (storyCur.o.manual || evs.length) { F.apLock = 1e9; F.atLock = 1e9; F.c.apOn = false; F.c.atOn = false; }
  }
  const g = F.world.geo, q = { lat: 0, lon: 0 };
  const aps = F.world.map((w, i) => { g.ll(w.wx, w.wz, q);
    return { id: w.id, lat: q.lat, lon: q.lon, len: w.len, hd: w.hd, elev: i < 2 || !w.gen ? w.ap.elev : Math.round(F.world.ref(w.wx)), gen: !!w.gen, name: w.ap.name || w.ap.city }; });
  return { km: c.km, pax: F.pax, fuel: Math.round(F.fuel), brg, from: from.id, to: to2.id, aps, tod,
    services: Object.assign({}, F.boardServices || STARTER_SERVICES),
    air: !!(storyCur && storyCur.o.air), thr: storyCur && storyCur.o.air ? storyCur.o.air.thr : 0 };
}
function game_contracts_raw() {
  const ap = AP_BY[save.loc], p = PL_BY[save.plane];
  const list = contractsFor(p, ap.id, save.flights * 7919 + ap.id.charCodeAt(0) * 131 + ap.id.charCodeAt(2));
  list.forEach(c => { let h = save.flights * 31; for (const ch of c.to) h = (h * 33 + ch.charCodeAt(0)) % 997; c.dem = 0.8 + (h % 48) / 100; c.revenue = Math.round(c.revenue * c.dem); });
  return list;
}
// подведение итогов рейса: применяет деньги, опыт, износ; возвращает отчёт (повторный вызов вернёт тот же)
export function game_finish() {
  const f = F; if (!f) return null;
  if (applied && lastResult) return lastResult;
  const r = settle(f, contractCur, { rep: save.rep, copilot: save.copilot, fuelMul: save.fuelMul || 1, crews: save.crews || 0 });
  const story = storyCur, drill = !!f.drill || tut, rkBefore = rankOf(save.xp).i;
  let storyOut = null;
  if (story) storyOut = storyResult(story, r, f);
  if (!drill && !story) {
    if (save.fuel && f.serviceOrdersApplied) {
      save.fuel[f.p.id] = Math.max(0, Math.min(f.p.fuelCap, Math.round(f.fuel + (f.unloadedFuel || 0))));
      // Топливо оплачено при заправке на стоянке — не списываем стоимость расхода второй раз.
      r.net += r.fuelCost;
      r.fuelCost = 0;
    }
    save.money = Math.max(Math.min(save.money, CASH_RESERVE), save.money + r.net);
    if (r.kind !== 'abort') save.flights++;
    if (r.kind === 'ok' || r.kind === 'overrun') save.loc = f.locAfter;
    { const st = save.stat; st.maxKm = Math.max(st.maxKm, r.km); st.min += f.simTime / 60; if (r.kind === 'ok' && r.stars >= 4) { st.streak++; st.best = Math.max(st.best, st.streak); } else if (r.kind !== 'abort') st.streak = 0;
      if (r.kind === 'ok') { save.top.push({ sink: r.sink, ap: f.toAp.id, pl: f.p.short }); save.top.sort((a, b) => a.sink - b.sink); save.top = save.top.slice(0, 10); } }
    if (r.kind === 'ok') { save.landings++; save.pax += r.pax; if (save.bestSink == null || r.sink < save.bestSink) save.bestSink = r.sink; }
    if (r.kind !== 'abort') {
      const id = f.p.id;
      save.wear[id] = Math.min(100, (save.wear[id] || 0) + (r.km / 60) * (f.flex ? 0.75 : 1) + (r.sink > 2.4 ? 8 : 0) + r.evFail * 5 + (r.kind === 'crash' ? 30 : 0));
      const dr = r.kind === 'ok' ? (r.stars - 3) * 2 + (r.sched > 0 ? 1 : r.sched < 0 ? -2 : 0) : r.kind === 'crash' ? -15 : r.kind === 'overrun' ? -6 : -4;
      save.fatigue = Math.min(100, (save.fatigue || 0) + 3 + (f.simTime / 60) * 0.3 * (save.copilot ? 0.6 : 1)); save.fuelMul = Math.max(0.8, Math.min(1.5, (save.fuelMul || 1) + (Math.random() - 0.5) * 0.25));
      r.repD = dr; save.rep = Math.max(0, Math.min(100, save.rep + dr));
      if (save.lease[id] > 0 && !save.owned.includes(id)) { save.lease[id]--; if (!save.lease[id]) { delete save.lease[id]; if (save.plane === id) save.plane = save.owned[0]; } }
    }
    if (r.kind !== 'abort') { save.journal = (save.journal || []); save.journal.unshift({ a: f.fromAp.id, b: f.toAp.id, pl: f.p.short, t: r.kind === 'ok' ? r.quality : r.kind, st: r.stars || 0, sink: r.sink == null ? null : r.sink, km: Math.round(r.km), net: r.net, min: Math.round(f.simTime / 60) }); save.journal = save.journal.slice(0, 40); }
    if (r.broken) { save.broken = save.broken || {}; save.broken[f.p.id] = r.broken; }
    save.xp += r.xp; save.evOk += r.evOk; save.evLate += r.evLate; save.evFail += r.evFail;
  }
  let extra = '';
  if (lessonCur) { const ok = lessonCur.pass(r), first = ok && !save.school[lessonCur.id]; if (first) { save.school[lessonCur.id] = true; save.xp += 60; } extra = ok ? 'Урок пройден' + (first ? ' (+60 XP)' : '') : 'Урок не пройден — попробуйте ещё раз'; }
  if (tut) { const ok = r.kind === 'ok', first = ok && !save.school.t1; if (first) { save.school.t1 = true; save.xp += 100; } extra = ok ? 'Обучающий полёт пройден' + (first ? ' (+100 XP)' : '') : 'Обучающий полёт не завершён — попробуйте ещё раз'; }
  if (f.daily && r.kind === 'ok') { if (save.daily[f.daily] == null || r.sink < save.daily[f.daily]) save.daily[f.daily] = r.sink; extra = 'Испытание дня: лучшая посадка ' + save.daily[f.daily].toFixed(2) + ' м/с'; }
  if (storyOut) extra = storyOut.ok ? 'Награда: ' + fmtRub(storyOut.pay) + (storyOut.xp ? ' · +' + storyOut.xp + ' XP' : '') : 'Условия миссии не выполнены';
  const rk = rankOf(save.xp);
  const title = story ? (storyOut.ok ? 'Миссия выполнена' : 'Миссия не выполнена') : drill ? 'Тренировка окончена' : { ok: r.quality, crash: 'Катастрофа', overrun: 'Выкатились за полосу', forced: 'Рейс сорван', missed: 'Аэропорт пролетели', abort: 'Взлёт прерван' }[r.kind] || r.kind;
  if (!drill && !story) {
    if (r.broken) extra = (extra ? extra + '\n' : '') + 'Самолёт повреждён. Ремонт в ангаре: ' + fmtRub(r.broken.cost);
    if (r.fine) extra = (extra ? extra + '\n' : '') + 'Выплаты пострадавшим: −' + fmtRub(r.fine);
    if (r.frostFine) extra = (extra ? extra + '\n' : '') + 'Взлёт с обледеневшим крылом, штраф: −' + fmtRub(r.frostFine);
  }
  lastResult = { title, drill, kind: r.kind, reason: r.reason, stars: r.stars || 0, sink: r.sink == null ? null : r.sink, revenue: r.revenue, fuelCost: r.fuelCost, ops: r.ops, fee: r.fee, repair: r.repair, net: r.net, netText: fmtRub(r.net),
    xp: r.xp, km: Math.round(r.km), pax: r.pax, fuelUsed: Math.round(r.fuelUsed), paxStars: r.paxStars || 0, evLog: (r.evLog || []).map(e => ({ title: e.title, outcome: e.outcome })), crewInc: r.crewInc || 0, bonus: r.bonus || 0, pen: r.pen || 0,
    rankUp: rk.i > rkBefore ? rk.name : '', extra, money: save.money, moneyText: fmtRub(save.money), story: storyOut };
  if (story && storyPrev != null) { save.plane = storyPrev; storyPrev = null; }
  applied = true;
  return lastResult;
}
export function game_drills() { return EVENT_IDS.filter(id => !EVENT_DEFS[id].hidden).map(id => ({ id, short: EVENT_DEFS[id].short, desc: EVENT_DEFS[id].desc })); }
export function game_dump_json() { return JSON.stringify(save); }

// ======================= сюжет =======================
const storyDone = id => save.story.done[id];
function storyOpen(id) { return id === 1 || !!(storyDone(id - 1) && storyDone(id - 1).ok); }
const WX_LBL = ['штиль', 'обычная', 'сложная'], TOD_LBL = ['день', 'закат', 'ночь'];
// итог миссии: проверка условий, награда, опыт, запись прогресса; подменяет финансы рейса (расходы платит компания)
function storyResult(m, r, f) {
  // финал: угон по предложению мошенников
  if (m.id === FINAL_ID && f.scam === 'yes') {
    const prev = storyDone(m.id);
    if (f.hijackWin || f.shot) {
      const win = !!f.hijackWin, pay = win ? SCAM.pay : 0, xp = win ? 200 : 0;
      save.story.final = win ? 'win' : 'lose'; save.story.done[m.id] = { ok: true, got: [], scam: true, n: 1 };
      save.money += pay; save.xp += xp;
      r.revenue = pay; r.fuelCost = 0; r.ops = 0; r.fee = 0; r.repair = 0; r.net = pay; r.xp = xp; r.bonus = 0;
      return { id: m.id, title: m.t, ok: win, first: true, pay, xp, goals: [{ t: 'Согласиться на угон самолёта', ok: true }, { t: 'Уцелеть при перехвате истребителями (шанс 35%)', ok: win }], text: win ? SCAM.win : SCAM.lose, next: 0, last: true, finalEnd: true };
    }
    r.revenue = 0; r.fuelCost = 0; r.ops = 0; r.fee = 0; r.repair = 0; r.net = 0; r.xp = 0; r.bonus = 0;
    return { id: m.id, title: m.t, ok: false, first: !(prev && prev.ok), pay: 0, xp: 0, goals: [{ t: 'Выполнить уговор: уйти с маршрута и уцелеть', ok: false }], text: r.kind === 'ok' ? SCAM.noShow : m.lose, next: 0, last: false };
  }
  const must = (m.must || []).map(g => ({ t: g.t, ok: goalOk(g, r, f) }));
  const ok = r.kind === 'ok' && must.every(g => g.ok);
  const bon = (m.bonus || []).map(g => ({ t: g.t, ok: ok && goalOk(g, r, f), bonus: true }));
  const hit = bon.map((g, i) => g.ok ? i : -1).filter(i => i >= 0);
  const prev = storyDone(m.id), first = !(prev && prev.ok);
  let pay = 0, xp = 0;
  if (ok) {
    pay = payFor(m, prev, hit);
    if (first) xp = 40 + 12 * hardOf(m) * 2;
    const got = [...new Set([...(prev && prev.got ? prev.got : []), ...hit])];
    save.story.done[m.id] = { ok: true, got, best: Math.min(r.sink == null ? 99 : r.sink, prev && prev.best != null ? prev.best : 99), n: ((prev && prev.n) || 0) + 1 };
    if (m.id === FINAL_ID && !save.story.final) save.story.final = 'safe';
    save.money += pay; save.xp += xp;
  } else { save.story.fails = (save.story.fails || 0) + 1; }
  r.revenue = pay; r.fuelCost = 0; r.ops = 0; r.fee = 0; r.repair = 0; r.net = pay; r.xp = xp; r.bonus = 0;
  return { id: m.id, title: m.t, ok, first, pay, xp, goals: [...(r.kind === 'ok' ? [{ t: 'Посадка на аэродроме назначения', ok: r.kind === 'ok' }] : [{ t: 'Посадка на аэродроме назначения', ok: false }]), ...must, ...bon], text: ok ? m.win : m.lose, next: ok && m.id < STORY.length ? m.id + 1 : 0, last: m.id === STORY.length };
}
export function story_list() {
  const dn = Object.keys(save.story.done).filter(k => save.story.done[k].ok).length;
  let total = 0, earned = 0;
  const chapters = CHAPTERS.map(ch => ({ n: ch.n, t: ch.t, d: ch.d, missions: STORY.filter(m => m.ch === ch.n).map(m => {
    const d = storyDone(m.id), pl = PL_BY[m.pl]; total += m.pay;
    return { id: m.id, t: m.t, pl: m.pl, plName: pl.short, a: m.a, b: m.b, km: Math.round(distKm(AP_BY[m.a], AP_BY[m.b])), pay: m.pay, open: storyOpen(m.id), done: !!(d && d.ok), bonus: d && d.got ? d.got.length : 0, bonusMax: m.bonus.length };
  }) }));
  return { chapters, done: dn, count: STORY.length, total, final: save.story.final, money: save.money, moneyText: fmtRub(save.money) };
}
export function story_info(id) {
  const m = STORY_BY[+id]; if (!m) return null;
  const p = PL_BY[m.pl], A = AP_BY[m.a], B = AP_BY[m.b], d = storyDone(m.id), km = distKm(A, B);
  const evs = (m.o.ev || []).map(e => EVENT_DEFS[e[0]] ? EVENT_DEFS[e[0]].short : e[0]);
  const done = !!(d && d.ok), got = d && d.got ? d.got : [];
  return { id: m.id, ch: m.ch, chName: CHAPTERS[m.ch - 1].t, t: m.t, story: m.story, hint: m.hint, plane: p.id, planeName: p.name, planeShort: p.short, seats: p.seats,
    from: A.id, fromName: A.city + ' (' + A.name + ')', to: B.id, toName: B.city + ' (' + B.name + ')', km: m.o.air ? m.o.air.d : Math.round(km), eta: m.o.air ? Math.round(m.o.air.d * 1000 / (m.o.air.v * 0.75) / 60 + 2) : etaMin(km), air: !!m.o.air, startH: m.o.air ? m.o.air.h : 0, ap: !!(m.o.manual || (m.o.ev || []).length) && !!m.o.air,
    wx: WX_LBL[m.o.wx || 0], tod: TOD_LBL[m.o.tod || 0], winter: m.o.season === 2, load: Math.round((m.o.load || 0.8) * 100), events: evs, manual: !!m.o.manual, noCfg: !!m.o.noCfg,
    must: (m.must || []).map(g => g.t), bonus: m.bonus.map((g, i) => ({ t: g.t, got: got.includes(i) })), pay: m.pay, payText: fmtRub(m.pay), replay: Math.round(m.pay * 0.25), replayText: fmtRub(Math.round(m.pay * 0.25)),
    bonusPay: Math.round(m.pay * 0.15), open: storyOpen(m.id), done, win: m.win, final: m.id === FINAL_ID, finalState: m.id === FINAL_ID ? save.story.final : null };
}
export function sim_dbg_info() { const f = F; return f ? { plane: f.p.id, pax: f.pax, ev: f.evq.map(e => e.id), from: f.fromAp.id, to: f.toAp.id, roll: f.c.roll, rud: f.c.rud, rudUse: f.c.rudUse, taxiOps: f.taxiOps, asym: f.asym, eng: f.eng, t1: f.c.t1, t2: f.c.t2, thrA: f.thrA, manual: !f.assist.auto, cfg: f.assist.config, tod: f.tod } : null; }
