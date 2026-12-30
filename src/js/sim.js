// Физика полёта: продольная модель материальной точки с аэродинамикой, тягой, топливом.
// Вся логика без графики — её можно гонять в node (см. tools/bot.mjs).
import { PAX_KG, FUEL_PRICE } from './data.js';
import { EVENT_DEFS, planEvents, evWhen, needEvac, startEvac } from './events.js';
import { initDamage, updateDamage, touchdownDamage, gearCollapse, damageList, smash, crash, roughGround, airStrike, groundHit, touchdownWreck } from './damage.js';
import { buildWorld, terrainAt, toWorld, toLocal } from './terrain.js';
import { prepGround, groundPaved, groundInWall } from './ground.js';

export const DEG = Math.PI / 180;
export const G = 9.80665;
export const FLAP_DCL = [0, 0.2, 0.45, 0.7, 0.95];
export const FLAP_CD = [0, 0.008, 0.02, 0.035, 0.055];
export const FLAP_AS = [15, 15.5, 16, 16.5, 17].map(d => d * DEG);
export const FLAP_NAMES = ['0', '1', '2', '3', 'ПОЛН'];
const CL0 = 0.15, CLA = 5.0;
export const GS_DEG = 3;
export const GS_TAN = Math.tan(GS_DEG * DEG);
export const APPR_ALT = 1500; // высота выхода на глиссаду, м
export const AIM_OFFSET = 300; // точка касания за торцом, м
const IDLE = 0.06;
const wrapPi = a => { while (a > Math.PI) a -= 2 * Math.PI; while (a < -Math.PI) a += 2 * Math.PI; return a; };
const FLARE_H = 14;

// Схема аэродрома в системе «ось X вдоль полосы, Z вправо от оси»: рулёжная дорожка z=135,
// три съезда, перрон и стоянка (гейт) перед терминалом.
export const TAXI_Z = 135, GATE_Z = 205;
// большие аэропорты (длинная полоса): 5 съездов, вторая рулёжка «Браво», связки и большой перрон с дальним гейтом
export const BIG_LEN = 3600, TAXI_Z2 = 225, GATE_Z_BIG = 305;
// вымышленный аэропорт XIA целиком из 3D-модели: рулёжки, съезды и гейт взяты из самой модели
// (система: X вдоль полосы от торца, Z вправо; модель сдвинута на +1500 по X и +640 по Z)
const XIA_RECTS = (() => {
  const r = [[-60, 2860, -40, 40], [420, 2940, 1240, 1320],      // ВПП 1 и 2 (с концевыми площадками)
    [12, 2788, 164, 202], [92, 2708, 244, 282],                     // рулёжки А и Б (у ВПП 1)
    [492, 2868, 1078, 1116], [112, 2808, 998, 1036]];               // рулёжки Ц и Д (у ВПП 2)
  for (const c of [20, 1120, 1660, 2780]) r.push([c - 14, c + 14, 30, 185]);        // съезды N1..N4
  for (const c of [500, 1340, 1920, 2860]) r.push([c - 14, c + 14, 1095, 1250]);    // съезды S1..S4
  for (const c of [840, 1400, 1920, 2360, 2700]) r.push([c - 14, c + 14, 180, 266]);  // связки А-Б
  for (const c of [510, 1040, 1600, 2060, 2680, 2790]) r.push([c - 14, c + 14, 1018, 1100]);  // связки Д-Ц
  r.push([860, 1700, 280, 1000]);                                  // главный перрон
  return r;
})();
// скоростные съезды: отрезки (x1,z1)->(x2,z2), полуширина 22 м
const XIA_EXITS = [[1789, 0, 2127, 183], [2189, 0, 2527, 183], [1011, 0, 673, 183], [611, 0, 273, 183],
  [2169, 1280, 2507, 1097], [2469, 1280, 2807, 1097], [853, 1280, 1191, 1097], [553, 1280, 891, 1097]];
const segDist = (px, pz, ax, az, bx, bz) => { const dx = bx - ax, dz = bz - az, t = Math.max(0, Math.min(1, ((px - ax) * dx + (pz - az) * dz) / (dx * dx + dz * dz))); return Math.hypot(px - ax - t * dx, pz - az - t * dz); };
export const frameOf = (x0, len, id) => {
  if (id === 'XIA') {
    return { x0, len, big: true, xia: true, gx: x0 + 1300.5, gz: 429, tz: 183, tz2: 263,
      conn: [20, 1120, 1660, 2780].map(c => x0 + c), links: [840, 1400, 1920].map(c => x0 + c),
      term: { ax0: 840, ax1: 1640, z: 470 } };
  }
  const big = len >= BIG_LEN;
  return { x0, len, big, gx: x0 + len * 0.45, gz: big ? GATE_Z_BIG : GATE_Z, tz: TAXI_Z, tz2: big ? TAXI_Z2 : null,
    conn: (big ? [0.05, 0.2, 0.5, 0.8, 0.94] : [0.06, 0.5, 0.93]).map(f => x0 + len * f + 12), links: big ? [0.2, 0.45, 0.7].map(f => x0 + len * f) : null };
};
const seg = (ax, az, bx, bz) => { const d = Math.hypot(bx - ax, bz - az) || 1; return [(bx - ax) / d, (bz - az) / d, d]; };
// ломаная -> путевые точки со срезанными углами
function chamfer(poly, R) {
  const out = [];
  for (let k = 1; k < poly.length; k++) {
    const P = poly[k], A = poly[k - 1];
    if (k < poly.length - 1) {
      const [ux, uz, d1] = seg(A.x, A.z, P.x, P.z), N = poly[k + 1], [wx, wz, d2] = seg(P.x, P.z, N.x, N.z);
      const r1 = Math.min(R, d1 * 0.45), r2 = Math.min(R, d2 * 0.45);
      if (Math.abs(ux * wz - uz * wx) < 0.15) out.push({ x: P.x, z: P.z, v: 11, key: k });
      else out.push({ x: P.x - ux * r1, z: P.z - uz * r1, v: 4, key: k }, { x: P.x + wx * r2, z: P.z + wz * r2, v: 4, key: k });
    } else out.push({ x: P.x, z: P.z, v: 0, key: k });
  }
  return out;
}

const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const lerpTab = (tab, f) => {
  const i = Math.min(tab.length - 2, Math.max(0, Math.floor(f)));
  return tab[i] + (tab[i + 1] - tab[i]) * (f - i);
};

export function atmos(h, dT = 0) {
  let T, rho;
  if (h < 11000) { T = 288.15 - 0.0065 * h; rho = 1.225 * Math.pow(T / 288.15, 4.2559); }
  else { T = 216.65; rho = 0.3639 * Math.exp(-(h - 11000) / 6341.6); }
  if (dT) { rho *= T / (T + dT); T += dT; }
  return { T, rho, a: Math.sqrt(1.4 * 287.05 * T), sigma: rho / 1.225 };
}
export const clmaxCfg = f => CL0 + FLAP_DCL[f] + CLA * FLAP_AS[f];
export const stallIAS = (m, f, S) => Math.sqrt(2 * m * G / (1.225 * S * clmaxCfg(f)));
export const glideH = (distToTouch) => Math.max(0, distToTouch) * GS_TAN;

const c0apOn = f => f.c.apOn;

const _tw = { x: 0, z: 0 };
export class Flight {
  constructor(o) {
    this.p = o.plane;
    this.fromAp = o.from; this.toAp = o.to;
    // Игровой учебный канал ILS, не реальная опубликованная частота аэродрома.
    this.ilsFreq = 108.10 + (Array.from(String(o.to.id || '')).reduce((n, ch) => n + ch.charCodeAt(0), 0) % 78) * 0.05;
    this.distM = o.distM;
    this.D = o.distM; // порог ВПП назначения
    this.rwy0 = { s: 0, e: o.from.rwy };
    this.rwy1 = { s: this.D, e: this.D + o.to.rwy };
    this.elev = o.from.elev; this.elevA = o.from.elev;
    this.pax = o.pax;
    this.payload = o.pax * PAX_KG;
    this.fuel = o.fuelKg; this.fuel0 = o.fuelKg; this.tk = [o.fuelKg * 0.35, o.fuelKg * 0.35, o.fuelKg * 0.30]; this.xfeed = false; this.leak = 0; this.leakSide = 0;
    this.K = 1 / (Math.PI * this.p.e * this.p.ar);
    this.assist = Object.assign({ auto: true, config: true, hints: true }, o.assist || {});
    this.tod = o.tod || 0; // 0 день, 1 сумерки, 2 ночь
    this.recAlt = o.recAlt || 9600;

    this.yPos = 0; this.psi = 0; this.phi = 0; this.brg = o.bearing || 0; // боковое смещение, курс и крен относительно оси ВПП
    this.taxiOps = o.taxi !== false; // полный цикл: гейт → рулёжка → ВПП → ... → гейт
    this.fr0 = frameOf(0, o.from.rwy, o.from.id); this.fr1 = frameOf(this.D, o.to.rwy, o.to.id);
    this.x = 40; this.h = 0; this.v = 0; this.gamma = 0; this.theta = 0;
    if (this.taxiOps) { this.x = this.fr0.gx; this.yPos = this.fr0.gz; this.psi = o.cold ? Math.PI / 2 : -Math.PI / 2; } // холодный старт: носом к терминалу, выезд пушбэком; иначе носом к рулёжке
    this.thrAct = 0; this.thrA = [0, 0]; this.Ti = [0, 0]; this.gearPos = 1; this.flapAct = 2;
    this.onGround = true; this.airborneOnce = false;
    this.time = 0; this.simTime = 0; this.acc = 0;
    this.c = { stick: 0, thr: 0, gear: true, flaps: 2, brake: true, rev: false, abrk: 0, split: false, t1: 0, t2: 0, apOn: false, apAlt: 1500, appr: false, nav1Freq: 110.30, vsHold: false, vsSel: 0, atOn: false, warp: 1, roll: 0, nav: true, hdgM: false, hdgSel: null, spdSel: null, rud: 0, rudUse: !!o.rudUse, taxiAuto: false };
    this.apprCap = false; this.vsCmdS = 0; this.gHold = null;
    this.td = null; this.done = false; this.result = null;
    this.warnings = new Set(); this.incidents = []; this.msgs = []; this.crewStageDone = {}; this.crewDialogue = null; this.ecamPrevious = new Set(); this.ecamChanges = []; this.track = []; this.marks = []; this._rec = -9; this.radio = []; this.atcDone = {}; this.trf = []; this.hold = null; this.trfId = 0; this.clrTo = true; this.trfPlan = {};
    { const r = o.rnd || Math.random; this.starOff = (r() < 0.5 ? -1 : 1) * (5000 + r() * 7000); const lv = (o.wx && o.wx.level) || 0;
      this.holdPlan = !o.force && !o.drill && r() < 0.12 + 0.1 * lv; this.aheadPlan = !o.force && !o.drill && r() < 0.4; this.holdTo = !o.force && !o.drill && o.taxi !== false && r() < 0.3; this.cruiseTrf = !o.force && !o.drill && r() < 0.6; }
    this.thk = 0; this.trackHold = o.trackHold !== false; this.driftK = o.driftK == null ? 0.5 : o.driftK; this.copilot = !!o.copilot; this.cs = (o.callsign || ('RA' + (100 + Math.floor((o.km || 500) * 7) % 900)));
    this.stats = { maxG: 1, stallT: 0, overT: 0, gpws: 0, tail: false };
    this.autoDescDone = false; this.autoEngaged = false; this.vecLeg = 0;
    this.cfgTimer = 0; this.flapMsgT = 0; this.maxV = 0;
    this.gnd = { dep: null, arr: null }; this.routeVer = 0; this.routeRole = 'dep';
    this.lined = false; this.parked = false; this.guide = null; this.route = null; this.ri = 0; this.routePoly = null; this.autoSteer = 0; this.autoV = 0; this._inEngaged = false; this._routeT = 0; this.inXc = undefined;
    this._cooldown = {};
    // аварийные ситуации
    this.dISA = o.wx && o.wx.level ? Math.max(-25, Math.min(25, o.wx.temp - (15 - 0.0065 * o.from.elev))) : 0; this.m0 = 0; this.scN = 0;
    this.cold = !!o.cold; this.startReq = false; this.startT = 0; this.apu = false; this.flex = !!o.flex; this.cg = o.cg || 0.25;
    this.cockpitLevel = Math.max(0, Math.min(2, Math.round(Number(o.cockpitLevel) || 0)));
    this.apuRequested = false; this.apuStartT = 0;
    this.apuFuelFlowKgH = 0; this.apuFuelUsedKg = 0;
    this.elec = {
      battery: !this.cold, batteryCharge: 1.0, externalPower: false,
      apuGen: false, engineGen1: !this.cold, engineGen2: !this.cold,
      avionics: !this.cold, dcBus: !this.cold, acBus: !this.cold, voltage: this.cold ? 0 : 28,
      ratDeployed: false, ratSpool: 0, ratReady: false, ratPowerPct: 0,
      emergencyPower: false, emergencyAcBus: false, essentialBus: !this.cold, loadShed: false
    };
    const systemsAuto = !this.cold;
    this.systems = {
      fuel: {
        pumpLF: systemsAuto, pumpLA: systemsAuto, pumpRF: systemsAuto, pumpRA: systemsAuto,
        centerL: systemsAuto, centerR: systemsAuto, pressureL: 0, pressureR: 0,
        transferL: 0, transferR: 0
      },
      hyd: {
        pumpGreen: systemsAuto, pumpYellow: systemsAuto, yellowElectricPump: false, electricPump: false, ptu: systemsAuto,
        green: 0, yellow: 0, blue: 0, accumulatorPressure: systemsAuto ? 2800 : 0, accumulatorActive: false, ratAvailable: false
      },
      air: {
        bleed1: systemsAuto, bleed2: systemsAuto, apuBleed: false,
        pack1: systemsAuto, pack2: systemsAuto, pressAuto: systemsAuto, outflowOpen: false,
        cabinAlt: 0, cabinTemp: 22, cabinDiff: 0, pressTarget: 2200,
        landingAlt: Number(this.toAp && this.toAp.elev) || 0, bleedPressure: 0, packFlow: 0, oxygenOn: !this.cold, oxygenDeployed: false
      },
      anti: { engine1: false, engine2: false, wing: false, probe: false, window: false }
    };
    this.tugService = o.tugService !== false;
    this.eng = o.cold ? [0, 0] : [1, 1]; this.fire = null; this.hyd = false; this.altGear = false; this.apLock = 0; this.atLock = 0;
    this.comfort = 100; this.comfortMsg = 0; this.declared = null; this.gate = { board: 0, fuel: 0, bags: 0, done: !(o.cold && o.taxi !== false) }; this.closedIds = new Set(); this.emDescent = false; this.rwyBlocked = false; this.ga = false; this.gaCount = 0; this.fade = 0; this.fadeText = ''; this.diverted = false;
    this.fx = { ice: 0, turb: 0, rollBias: 0, adc: false, iasErr: 0, altErr: 0, gps: false, fog: 0, smoke: 0, ws: 0, slick: 0, brakeFail: 0, ebrake: false, gearOne: 0, tire: 0, gearStuck: false, noRetract: false, flapJam: false, belts: false, anti: false, traffic: null, flash: 0, elec: false };
    initDamage(this);
    this.frost = o.frost ? 1 : 0; this.deiced = !!o.deiced; this.frostFlew = false;
    // инерция: тяжёлые самолёты реагируют на штурвал медленнее (A380 ≈ 0.5, A320 ≈ 0.9, CRJ ≈ 1.1)
    this.agil = Math.max(0.42, Math.min(1.12, Math.pow(60000 / ((o.plane || {}).mtow || 60000), 0.32)));
    this.ev = null; this.evLog = []; this.alerts = new Set(); this.drill = !!o.drill;
    this.rnd = o.rnd || Math.random;
    this.wx = o.wx || { dir: o.bearing || 0, spd: 0, gust: 0, vis: 10000, visD: 10000, rain: 0, rainD: 0, temp: 14, qnh: 1013 };
    this.wl = { x: 0, z: 0 }; this.gustF = 0;
    this.wxNow = { vis: this.wx.vis, visVisual: this.wx.vis, rain: this.wx.rain, rainVisual: this.wx.rain, cloud: this.wx.cloud == null ? 0.35 : this.wx.cloud,
      storm: this.wx.storm ? 1 : 0, fog: this.wx.fog ? 1 : 0, snow: this.wx.snow ? 1 : 0,
      temp: this.wx.temp == null ? 14 : this.wx.temp };
    this.origTo = o.to; this.divTo = null; this.tfA = 0;
    this.tf = { a: 0, c: 1, s: 0, ox: 0, oz: 0 };
    this.hd0 = o.hd0 == null ? null : o.hd0; this.hd1 = o.hd1 == null ? null : o.hd1; this.real = this.hd0 != null && this.hd1 != null; this.rebased = false; this.arrDone = false;
    if (this.real) { const a0 = (this.hd0 - this.brg) * DEG; this.tf = { a: a0, c: Math.cos(a0), s: Math.sin(a0), ox: 0, oz: 0 }; }
    this.world = buildWorld(o.from, o.to, o.distM, o.plane, this.hd0, this.hd1);
    this._tw = 0;
    this.updateMass();
    this.computeSpeeds();
    this.aero(); // начальные величины
    this.evq = planEvents(this, o.emerg ?? 0, o.force, this.rnd, !!o.force);
    if (o.extraEv && o.extraEv.length) this.evq = [...this.evq, ...planEvents(this, 0, o.extraEv, this.rnd, false)];
    this.fatigue = o.fatigue || 0; this.microT = 120 + this.rnd() * 120;
    this.push = null; this.pushbackRequested = false; this.pushbackDone = false;
    if (this.taxiOps && !this.cold) {
      this.c.taxiAuto = false;
      this.setRoute(this.buildOutRoute());
      this.msg('Маршрут руления готов. Управляйте самолётом вручную.');
    }
  }

  // ---------- руление ----------
  setRoute(poly) { this.routePoly = poly; this.route = chamfer(poly, 16); this.ri = 0; this.routeVer++; }
  // настоящая схема аэродрома: role 'dep' — ставит самолёт на стоянку, 'arr' — запоминает для прилёта
  setGround(o) {
    if (!o || !o.id || !(o.len > 0)) return false;
    if (o.role === 'dep') {
      if (!this.taxiOps || this.airborneOnce || this.time > 0 || o.id !== this.fromAp.id || !o.dep || !o.dep.stand) return false;
      const g = this.gnd.dep = prepGround(o), d = g.dep, f = this.fr0;
      f.gx = d.stand.x; f.gz = d.stand.z;
      const tail = d.push[d.push.length - 1], next = d.route[1] || d.route[0];
      const out = Math.atan2(next[1] - tail[1], next[0] - tail[0]);
      if (this.cold) { this.x = d.stand.x; this.yPos = d.stand.z; this.psi = d.stand.psi; }
      else { this.x = tail[0]; this.yPos = tail[1]; this.psi = out; this.pushbackDone = true; }
      this.osmStartStand = null;
      this.routeRole = 'dep';
      this.setRoute(this.buildOutRoute());
      return true;
    }
    if (!o.arr || !o.arr.stand) return false;
    this.gnd.arr = prepGround(o); this.inXc = undefined;
    return true;
  }
  groundOf(f) {
    const g = this.gnd; if (!g) return null;
    if (f === this.fr1) return g.arr && g.arr.id === this.toAp.id ? g.arr : null;
    return !this.rebased && g.dep && g.dep.id === this.fromAp.id ? g.dep : null;
  }
  // оставшаяся часть маршрута в координатах своего аэродрома — для зелёной линии на асфальте
  routeInfo() {
    const R = this.route, f = this.routeRole === 'arr' ? this.fr1 : this.fr0, g = this.groundOf(f);
    if (!R || !g || !this.onGround || !this.taxiOps || this.parked) return { ver: this.routeVer, id: '', pts: [] };
    const pts = [[Math.round((this.x - f.x0) * 10) / 10, Math.round(this.yPos * 10) / 10]];
    for (let i = this.ri; i < R.length; i++) pts.push([Math.round((R[i].x - f.x0) * 10) / 10, Math.round(R[i].z * 10) / 10]);
    return { ver: this.routeVer, id: g.id, flip: g.flip, len: g.len, pts };
  }
  setAirportSpawn(o) {
    if (!o || !this.taxiOps || this.airborneOnce || this.time > 0) return false;
    const x = Number(o.x), z = Number(o.z), taxiZ = Number(o.taxi_z);
    const side = Math.sign(Number(o.side) || z);
    if (!Number.isFinite(x) || !Number.isFinite(z) || !Number.isFinite(taxiZ) || !side) return false;
    if (Math.abs(x - this.fr0.gx) > Math.max(220, this.fr0.len * 0.18)) return false;
    if (Math.abs(z - this.fr0.gz) > Math.max(260, this.fr0.len * 0.20)) return false;
    if (Math.sign(z) !== side || Math.sign(taxiZ) !== side) return false;
    const inward = Math.abs(z) - Math.abs(taxiZ);
    if (inward < 12 || inward > 190) return false;
    this.x = x; this.yPos = z;
    this.fr0.gx = x; this.fr0.gz = z; this.fr0.side = side;
    if (this.fr0.big) {
      this.fr0.tz2 = taxiZ;
      this.fr0.tz = side * Math.abs(this.fr0.tz);
    } else {
      this.fr0.tz = taxiZ;
    }
    this.fr0.departureConn = this.fr0.conn.reduce((best, value) =>
      Math.abs(value - x) < Math.abs(best - x) ? value : best, this.fr0.conn[0]);
    if (this.fr0.big && this.fr0.links && this.fr0.links.length) {
      this.fr0.departureLink = this.fr0.links.reduce((best, value) =>
        Math.abs(value - x) < Math.abs(best - x) ? value : best, this.fr0.links[0]);
    }
    this.osmStartStand = { x, z, radius: 65 };
    this.psi = this.cold ? side * Math.PI / 2 : -side * Math.PI / 2;
    this.setRoute(this.buildOutRoute());
    return true;
  }
  buildOutRoute() {
    this.routeRole = 'dep';
    const g = this.groundOf(this.fr0);
    if (g && g.dep) {
      const d = g.dep, pt = w => ({ x: w[0], z: w[1], label: w[2] });
      const head = [{ x: this.x, z: this.yPos }];
      if (this.pushbackDone || !this.cold) return head.concat(d.route.slice(1).map(pt));
      return head.concat(d.push.slice(1, -1).map(w => ({ x: w[0], z: w[1], label: 'Буксировка' })), d.route.map(pt));
    }
    const f = this.fr0, cx = f.departureConn ?? f.conn[0];
    if (f.big) { const xl = f.departureLink ?? f.links[0]; return [{ x: this.x, z: this.yPos }, { x: f.gx, z: f.tz2, label: 'Рулёжная Браво' }, { x: xl, z: f.tz2, label: 'Рулёжная Браво' }, { x: xl, z: f.tz, label: 'Рулёжная Альфа' }, { x: cx, z: f.tz, label: 'Поворот к полосе' }, { x: cx, z: 0, label: 'Выезд на ВПП' }, { x: cx + 110, z: 0, label: 'Взлётная позиция' }]; }
    return [{ x: this.x, z: this.yPos }, { x: f.gx, z: f.tz, label: 'Рулёжная дорожка' }, { x: cx, z: f.tz, label: 'Поворот к полосе' }, { x: cx, z: 0, label: 'Выезд на ВПП' }, { x: cx + 110, z: 0, label: 'Взлётная позиция' }];
  }
  buildInRoute() {
    this.routeRole = 'arr';
    const g = this.groundOf(this.fr1);
    if (g && g.arr) {
      const x0 = this.fr1.x0, ex = g.arr.exits, need = this.v > 10 ? 130 : 40;
      let e = this.inXc === undefined ? undefined : ex.find(q => x0 + q.x === this.inXc);
      if (!e || x0 + e.x - this.x < -30) { e = ex.find(q => x0 + q.x - this.x > need) || ex[ex.length - 1]; this.inXc = x0 + e.x; }
      return [{ x: this.x, z: this.yPos }].concat(e.route.map(w => ({ x: x0 + w[0], z: w[1], label: w[2] })));
    }
    const f = this.fr1, dir = Math.cos(this.psi) >= 0 ? 1 : -1, need = this.v > 10 ? 130 : 40;
    const cs = f.conn.slice(); if (dir < 0) cs.reverse();
    let Xc = this.inXc;
    if (Xc === undefined || (Xc - this.x) * dir < 15) {
      Xc = cs.find(c => (c - this.x) * dir > need);
      if (Xc === undefined) Xc = cs[cs.length - 1];
      this.inXc = Xc;
    }
    if (f.big) {
      const xl = f.links.reduce((b, l) => Math.abs(l - Xc) < Math.abs(b - Xc) ? l : b, f.links[0]);
      return [{ x: this.x, z: this.yPos }, { x: Xc, z: 0, label: 'Съезд с полосы' }, { x: Xc, z: f.tz, label: 'Рулёжная Альфа' }, { x: xl, z: f.tz, label: 'Поворот на Браво' }, { x: xl, z: f.tz2, label: 'Рулёжная Браво' }, { x: f.gx, z: f.tz2, label: 'Поворот к гейту' }, { x: f.gx, z: f.gz, label: 'ГЕЙТ' }];
    }
    return [{ x: this.x, z: this.yPos }, { x: Xc, z: 0, label: 'Съезд с полосы' }, { x: Xc, z: f.tz, label: 'Рулёжная дорожка' }, { x: f.gx, z: f.tz, label: 'Поворот к гейту' }, { x: f.gx, z: f.gz, label: 'ГЕЙТ' }];
  }
  onPaved(x = this.x, y = this.yPos) {
    for (const f of [this.fr0, this.fr1]) {
      const ax = x - f.x0;
      const g = this.groundOf(f);
      if (g) { if (groundPaved(g, ax, y)) return true; continue; }
      if (f.xia) {
        for (const r of XIA_RECTS) if (ax >= r[0] && ax <= r[1] && y >= r[2] && y <= r[3]) return true;
        for (const e of XIA_EXITS) if (segDist(ax, y, e[0], e[1], e[2], e[3]) <= 22) return true;
        continue;
      }
      if (ax >= -60 && ax <= f.len + 60 && Math.abs(y) <= 40) return true;
      if (ax >= -40 && ax <= f.len + 40 && Math.abs(y - f.tz) <= 20) return true;
      if (Math.abs(y) >= 30 && Math.abs(y) <= 190) for (const c of f.conn) if (Math.abs(x - c) <= 22) return true;
      if (f.big) {
        if (ax >= f.len * 0.2 - 11 && ax <= f.len * 0.7 + 11 && Math.abs(y - f.tz2) <= 20) return true;
        for (const l of f.links) if (Math.abs(x - l) <= 18 && y >= Math.min(f.tz, f.tz2) - 18 && y <= Math.max(f.tz, f.tz2) + 18) return true;
        const apronSide = Number(f.side || 1);
        const apronZ0 = Math.min(f.tz2, apronSide * 345);
        const apronZ1 = Math.max(f.tz2, apronSide * 345);
        if (ax >= f.len * 0.2 && ax <= f.len * 0.7 && y >= apronZ0 && y <= apronZ1) return true;
        continue;
      }
      if (ax >= f.len * 0.28 && ax <= f.len * 0.62 && Math.abs(y) >= 145 && Math.abs(y) <= 235) return true;
      if (this.osmStartStand && Math.hypot(x - this.osmStartStand.x, y - this.osmStartStand.z) <= this.osmStartStand.radius) return true;
    }
    return false;
  }
  groundNav(dt) {
    const c = this.c;
    // Автоматическое руление отключено: маршрут остаётся подсказкой, а управление — у пилота.
    c.taxiAuto = false;
    if (!this.td && !this.airborneOnce) {
      this.lined = this.onRunway(this.x, this.yPos) && Math.abs(wrapPi(this.psi)) < 12 * DEG && Math.abs(this.yPos) < 20 && this.x > 20;
      if (this.lined && c.taxiAuto) { c.taxiAuto = false; c.brake = true; c.thr = c.t1 = c.t2 = 0; c.split = false; this.msg('Вы на полосе. Отпустите тормоз и дайте полный газ'); }
    } else if (this.td && this.td.onDest) {
      if (!this._inInit) { this._inInit = true; this.ri = 0; this._routeT = 0; }
      // пока на полосе — подбираем ближайший съезд
      this._routeT -= dt;
      if (this._routeT <= 0 && this.ri === 0 && this.onRunway(this.x, this.yPos) && this.v < 30) { this._routeT = 0.5; const ri = this.ri, old = this.inXc; this.setRoute(this.buildInRoute()); if (old === this.inXc) this.ri = ri; }
      const ga = this.groundOf(this.fr1), st = ga && ga.arr ? ga.arr.stand : null;
      const px = st ? this.fr1.x0 + st.x : this.fr1.gx, pz = st ? st.z : this.fr1.gz, ph = st ? st.psi : Math.PI / 2;
      if (!this.parked && Math.abs(this.x - px) < 14 && Math.abs(this.yPos - pz) < 14 && this.v < 0.4 && Math.abs(wrapPi(this.psi - ph)) < 0.7) {
        this.parked = true; this.msg('Самолёт на гейте'); this.finish('ok', ''); return;
      }
    }
    const R = this.route; if (!R) { this.guide = null; return; }
    const last = R.length - 1;
    while (this.ri < last) {
      const a = R[this.ri], b = R[this.ri + 1];
      if (Math.hypot(a.x - this.x, a.z - this.yPos) < 14) { this.ri++; continue; }
      // срезал угол: точка уже позади, а самолёт идёт по следующему отрезку
      const dx = b.x - a.x, dz = b.z - a.z, l2 = dx * dx + dz * dz || 1, t = ((this.x - a.x) * dx + (this.yPos - a.z) * dz) / l2;
      const off = Math.hypot(this.x - a.x - t * dx, this.yPos - a.z - t * dz);
      if (t > 0 && t <= 1 && off < 25) { this.ri++; continue; }
      // обошёл поворот широкой дугой: если уже едем по одному из следующих участков — берём его
      let jump = 0;
      if (off > 30) for (let k = this.ri + 1; k < Math.min(last, this.ri + 9); k++) {
        const p = R[k], q = R[k + 1], ex = q.x - p.x, ez = q.z - p.z, m2 = ex * ex + ez * ez || 1, u = Math.max(0, Math.min(1, ((this.x - p.x) * ex + (this.yPos - p.z) * ez) / m2));
        if (Math.hypot(this.x - p.x - u * ex, this.yPos - p.z - u * ez) < 12 && ex * Math.cos(this.psi) + ez * Math.sin(this.psi) > 0) { jump = k + 1; break; }
      }
      if (!jump) break;
      this.ri = jump;
    }
    const w = R[this.ri], dist = Math.hypot(w.x - this.x, w.z - this.yPos);
    const kp = this.routePoly[w.key];
    // расстояние до конца участка с тем же названием (до следующего поворота на другую рулёжку)
    let k = w.key, gd = Math.hypot(kp.x - this.x, kp.z - this.yPos);
    while (k + 1 < this.routePoly.length && this.routePoly[k + 1].label === kp.label) { gd += Math.hypot(this.routePoly[k + 1].x - this.routePoly[k].x, this.routePoly[k + 1].z - this.routePoly[k].z); k++; }
    this.guide = { x: this.routePoly[k].x, z: this.routePoly[k].z, label: kp.label || '', dist: gd };
    if (!c.taxiAuto || (this.td && !this.td.onDest)) return;
    const e = wrapPi(Math.atan2(w.z - this.yPos, w.x - this.x) - this.psi);
    this.autoSteer = clamp(e * 2.2, -1, 1);
    let vt = 11, d = dist;
    for (let j = this.ri; j <= last; j++) {
      if (j > this.ri) d += Math.hypot(R[j].x - R[j - 1].x, R[j].z - R[j - 1].z);
      vt = Math.min(vt, Math.sqrt(R[j].v * R[j].v + 2 * 1.1 * Math.max(0, d - (j === last ? 1.5 : 0))));
    }
    if (Math.abs(e) > 0.9) vt = Math.min(vt, 3);
    if (!this.onPaved()) vt = Math.min(vt, 6);
    if (!this.clrTo && !this.airborneOnce && Math.abs(this.yPos) <= 70 && Math.abs(this.yPos) > 28 && Math.abs(w.z) < Math.abs(this.yPos)) vt = 0;
    this.autoV = vt;
    c.thr = c.t1 = c.t2 = 0; c.split = false;
    c.brake = this.v > vt + 1.5 || (this.ri === last && dist < 3);
  }

  updateMass() { this.mass = this.p.oew + this.payload + this.fuel; }
  computeSpeeds() {
    const vs = stallIAS(this.mass, 2, this.p.S);
    const k = 1 + (0.25 - (this.cg || 0.25)) * 0.5;
    this.vr = vs * 1.15 * k; this.v1 = vs * 1.1 * k; this.v2 = vs * 1.22 * k;
  }
  atc(key, text) {
    if (this.atcDone[key]) return; this.atcDone[key] = 1;
    this.msgs.push({ t: this.time, text: '📻 ' + text }); if (this.msgs.length > 6) this.msgs.shift();
    this.radio.push(text); if (this.radio.length > 4) this.radio.shift();
  }
  gateTick(dt) {
    const g = this.gate; if (g.done) return;
    g.board = Math.min(1, g.board + dt / 22); g.fuel = Math.min(1, g.fuel + dt / 16); g.bags = Math.min(1, g.bags + dt / 18);
    if (g.board >= 1 && g.fuel >= 1 && g.bags >= 1) { g.done = true; this.msg('Обслуживание завершено: пассажиры на борту, топливо и багаж загружены'); this.atc('gate', this.cs + ', ' + this.fromAp.id + ' земля, буксировка разрешена, запускайтесь по готовности.'); }
  }
  // необработанный лёд мешает на взлёте и в наборе, за несколько минут полёта сходит
  frostTick(dt) {
    if (this.onGround || this.h < 15) return;
    if (!this.frostFlew) { this.frostFlew = true; this.msg('❄ На крыле лёд! Самолёт хуже держится в воздухе: добавьте скорость и не задирайте нос'); }
    this.frost = Math.max(0, this.frost - dt / 420);
  }
  microTick(dt) {
    if (this.fatigue < 80 || !this.airborneOnce || this.onGround || this.c.apOn || this.done) return;
    this.microT -= dt;
    if (this.microT <= 0) { this.microT = 100 + this.rnd() * 140; this.fx.rollBias = (this.rnd() < 0.5 ? -1 : 1) * 7; this.microUntil = this.time + 3; this.msg('Вы на секунду отвлеклись — усталость!'); }
    if (this.microUntil && this.time > this.microUntil) { this.microUntil = 0; if (!this.ev) this.fx.rollBias = 0; }
  }
  comfortTick(dt) {
    this.microTick(dt);
    if (this.frost) this.frostTick(dt);
    if (!this.airborneOnce || this.onGround || this.done) return;
    const fx = this.fx || {}; let loss = 0;
    const dn = Math.abs((this.nz || 1) - 1); if (dn > 0.35) loss += (dn - 0.35) * 6;
    if ((fx.turb || 0) > 0.4) loss += (fx.turb - 0.4) * 0.8;
    const bank = Math.abs(this.phi) / DEG; if (bank > 33) loss += (bank - 33) * 0.12;
    if (this.vs < -12 && this.h > 600) loss += 0.6;
    this.comfort = Math.max(0, this.comfort - loss * dt);
    if (this.comfort < 70 && !this.comfortMsg) { this.comfortMsg = 1; this.msg('Пассажиры встревожены, в салоне крики'); }
  }
  minVis() { const ap = this.toAp, cat = ap.rwy >= 3500 ? 3 : ap.rwy >= 2500 ? 2 : 1; return { cat, need: [0, 800, 350, 120][cat] }; }
  radioReq(k) {
    const cs = this.cs;
    const say = t => { this.msgs.push({ t: this.time, text: '📻 ' + t }); if (this.msgs.length > 6) this.msgs.shift(); this.radio.push(t); if (this.radio.length > 4) this.radio.shift(); };
    const grant = (reply, phrase) => { const readbackPhrase = String(phrase || '').replace(/[.\s]+$/, '') + ', ' + cs + '.'; this.pendingReadback = { phrase: readbackPhrase, kind: k }; say(reply + ' Повторите разрешение, включая позывной.'); };
    this.msgs.push({ t: this.time, text: '🧑‍✈️ ' + ({ clearance: 'Запрашиваю разрешение на вылет', push: 'Запрашиваю выталкивание и запуск', taxi: 'Запрашиваю руление', ready: 'Докладываю готовность к вылету', to: 'Запрашиваю взлёт', climb: 'Прошу эшелон выше', descent: 'Запрашиваю снижение', land: 'Запрашиваю посадку', goaround: 'Докладываю уход на второй круг', vacated: 'Докладываю освобождение ВПП', taxi_in: 'Запрашиваю руление к стоянке', stand: 'Запрашиваю стоянку', atis: 'Запрашиваю ATIS', position: 'Докладываю местоположение', pan: 'PAN-PAN, PAN-PAN, PAN-PAN', may: 'MAYDAY, MAYDAY, MAYDAY' }[k] || k) });
    if (k === 'crew_confirm') {
      if (!this.crewDialogue) { say(cs + ', активного пункта экипажа нет.'); return; }
      const d = this.crewDialogue;
      this.msgs.push({ t: this.time, text: '🧑‍✈️ ' + d.confirm });
      say('Второй пилот: Принято. ' + d.response);
      this.crewStageDone[d.key] = true;
      this.crewDialogue = null;
      return;
    }
    if (k === 'crew_unable') {
      if (!this.crewDialogue) { say(cs + ', активного пункта экипажа нет.'); return; }
      this.msgs.push({ t: this.time, text: '🧑‍✈️ Пункт пока не подтверждён: ' + this.crewDialogue.title });
      say('Второй пилот: Понял. Проверим этот пункт перед подтверждением.');
      return;
    }
    if (k === 'readback') {
      if (!this.pendingReadback) { say(cs + ', повторять нечего.'); return; }
      this.msgs.push({ t: this.time, text: '🧑‍✈️ ' + this.pendingReadback.phrase });
      say(cs + ', повторение верное, принято.');
      this.pendingReadback = null;
      return;
    }
    if (k === 'readback_wrong') {
      if (!this.pendingReadback) { say(cs + ', активного разрешения для повтора нет.'); return; }
      this.msgs.push({ t: this.time, text: '🧑‍✈️ Неверное подтверждение разрешения' });
      say(cs + ', повторите разрешение полностью, проверьте номер полосы и условия.');
      return;
    }
    if (k === 'clearance') {
      if (this.onGround && !this.airborneOnce) grant(cs + ', разрешён вылет по загруженному плану. Сверьте маршрут и ограничения.', 'Вылет разрешён по загруженному плану.');
      else say(cs + ', разрешение на вылет запрашивается только до начала полёта.');
    } else if (k === 'push') {
      if (this.onGround && !this.airborneOnce && this.cold && !this.startReq && this.gate && this.gate.done && !this.pushbackDone) grant(cs + ', выталкивание и запуск разрешены. Направление подтвердите с наземной службой.', 'Выталкивание и запуск разрешены.');
      else say(cs + ', выталкивание сейчас недоступно: проверьте стоянку, двигатели и готовность борта.');
    } else if (k === 'ready') {
      if (this.onGround && !this.airborneOnce && this.lined) say(cs + ', готовность к вылету принята. Ожидайте отдельного разрешения на взлёт.');
      else say(cs + ', доложите готовность после занятия предварительного старта.');
    } else if (k === 'taxi') { if (this.onGround && !this.airborneOnce) grant(cs + ', руление разрешено, держите связь.', 'Руление разрешено.'); else say(cs + ', отказ, вы в воздухе.'); }
    else if (k === 'to') {
      if (!this.onGround || this.airborneOnce) say(cs + ', отказ.');
      else if (this.rwyBusy('land0') || (this.externalRunway && this.externalRunway.depBusy)) say(cs + ', ожидайте, полоса занята.');
      else { this.clrTo = true; grant(cs + ', ветер ' + Math.round(((this.wx && this.wx.dir) || 0) / 10) * 10 + ', взлёт разрешён.', 'Взлёт разрешён.'); }
    } else if (k === 'climb') {
      if (!this.airborneOnce || this.onGround || this.dist < 150000 || this.ev) say(cs + ', эшелон сейчас недоступен.');
      else if (this.c.apAlt >= this.ceilLim - 600) say(cs + ', выше набрать нельзя, это ваш потолок.');
      else { this.c.apAlt = Math.min(this.ceilLim - 400, Math.round((this.c.apAlt + 1200) / 100) * 100); grant(cs + ', набор разрешён до ' + this.c.apAlt + ' метров.', 'Набор разрешён до ' + this.c.apAlt + ' метров.'); }
    } else if (k === 'descent') {
      if (!this.airborneOnce || this.onGround || this.h < 1200) say(cs + ', снижение по запросу пока недоступно.');
      else {
        const target = Math.max(300, Math.round((Math.max(0, this.h - 800)) / 100) * 100);
        grant(cs + ', снижение разрешено до ' + target + ' метров. Контролируйте ограничения маршрута.', 'Снижение разрешено до ' + target + ' метров.');
      }
    } else if (k === 'land') {
      if (this.dist > 25000 || this.onGround) say(cs + ', доложите на дальности двадцать.');
      else if (this.rwyBusy('land1') || (this.externalRunway && this.externalRunway.arrBusy)) say(cs + ', ожидайте, полоса занята другим бортом.');
      else grant(cs + ', ветер ' + Math.round(((this.wx && this.wx.dir) || 0) / 10) * 10 + ' ' + Math.round((this.wx && this.wx.spd) || 0) + ' м/с, посадку разрешаю.', 'Посадку разрешили.');
    } else if (k === 'goaround') {
      if (!this.airborneOnce || this.onGround) say(cs + ', сообщение об уходе на второй круг принято только в полёте.');
      else say(cs + ', уход на второй круг принят. Выполняйте опубликованную схему, ожидайте дальнейших указаний.');
    } else if (k === 'vacated') {
      if (this.onGround && this.td) grant(cs + ', освобождение ВПП принято. Доложите о занятии безопасной рулёжной дорожки.', 'ВПП освобождена, продолжаем по рулёжной дорожке.');
      else say(cs + ', освобождение ВПП пока не подтверждено.');
    } else if (k === 'taxi_in') {
      if (this.onGround && this.td) grant(cs + ', рулите к назначенной стоянке по свободной рулёжной дорожке.', 'Руление к назначенной стоянке разрешено.');
      else say(cs + ', руление к стоянке доступно после посадки.');
    } else if (k === 'atis') {
      const wx = this.wx || {};
      grant(cs + ', информация игрового ATIS: ветер ' + Math.round(wx.dir || 0) + ' градусов, ' + Math.round(wx.spd || 0) + ' метров в секунду, QNH ' + Math.round(wx.qnh || 1013) + '.', 'Информация ATIS принята.');
    } else if (k === 'position') {
      const phase = this.onGround ? (this.td ? 'после посадки на земле' : 'на земле') : 'в воздухе';
      say(cs + ', ваше положение принято: ' + phase + ', высота ' + Math.round(this.h || 0) + ' метров, до пункта назначения ' + Math.round((this.dist || 0) / 1000) + ' километров.');
    } else if (k === 'stand') {
      if (this.onGround && this.td) grant(cs + ', следуйте к стоянке по рулёжной дорожке. Доложите о прибытии.', 'Следуем к стоянке.');
      else say(cs + ', запрос стоянки пока недоступен.');
    } else if (k === 'pan' || k === 'may') {
      if (this.ev && !this.declared) {
        this.declared = k; this.trf = []; this.hold = null; this.starOff = 0; this.clrTo = true; this.holdTo = false;
        say(cs + ', принял ' + (k === 'may' ? 'бедствие' : 'срочное сообщение') + ', полоса в вашем распоряжении, службы готовы. Действуйте по своему усмотрению.');
      } else if (this.ev) say(cs + ', вас понял, сообщение уже принято.');
      else { this.incident('false', 'Ложная тревога по радио', 5, 9999); say(cs + ', уточните характер аварии. Вы не в аварийной ситуации?'); }
    }
  }
  hasElectricalPower() {
    return !!this.elec && (
      this.elec.externalPower ||
      (this.elec.battery && this.elec.batteryCharge > 0) ||
      this.elec.engineGen1 || this.elec.engineGen2 ||
      (this.apu && this.elec.apuGen) || this.elec.ratReady
    );
  }
  // The A320neo cockpit has no separate AVIONICS toggle in its original overhead model.
  // Its battery switch therefore powers the displays whenever an electrical source is available,
  // while Pro difficulty still leaves fuel, hydraulic and bleed systems under manual control.
  toggleAirbusBattery() {
    this.elec.battery = !this.elec.battery;
    this.elec.avionics = this.hasElectricalPower();
    this.msg('Аккумулятор ' + (this.elec.battery ? 'включён' : 'выключен') + '.');
  }
  systemsTick(dt) {
    const e = this.elec, sys = this.systems, hyd = sys.hyd, air = sys.air, fuel = sys.fuel;
    const enginePower = !!(e.engineGen1 || e.engineGen2);
    const apuPower = !!(this.apu && e.apuGen);
    const external = !!e.externalPower;
    const normalGeneration = enginePower || apuPower || external;

    // RAT is deployed automatically after loss of all normal generators in flight.
    // Its electrical output is available only after a short spin-up and sufficient airflow.
    if (!this.onGround && !normalGeneration && !e.ratDeployed) {
      e.ratDeployed = true;
      e.ratSpool = 0;
      this.msg('ОТКАЗ ГЕНЕРАТОРОВ — RAT автоматически выпущена.');
    }
    if (e.ratDeployed && !this.onGround) {
      e.ratSpool = Math.min(4.0, e.ratSpool + Math.max(0, dt));
      // Emergency generator output becomes usable only near normal RAT operating speed.
      const airflow = clamp((this.ias - 51.4) / 18.6, 0.0, 1.0);
      e.ratPowerPct = Math.round(airflow * 100);
      e.ratReady = e.ratSpool >= 4.0 && airflow >= 0.15;
    } else {
      e.ratReady = false;
      e.ratPowerPct = 0;
    }
    e.emergencyPower = !!e.ratReady && !normalGeneration;
    e.emergencyAcBus = !!e.ratReady;
    e.loadShed = !!e.emergencyPower;

    const fuelPumpCount = Number(!!fuel.pumpLF) + Number(!!fuel.pumpLA) + Number(!!fuel.pumpRF) + Number(!!fuel.pumpRA) + Number(!!fuel.centerL) + Number(!!fuel.centerR);
    // RAT operation uses a reduced essential-load profile; non-essential electric pumps and heaters are shed.
    const normalLoad = 0.35 + (e.avionics ? 0.65 : 0.10) + fuelPumpCount * 0.16
      + (hyd.electricPump ? 0.85 : 0) + (hyd.yellowElectricPump ? 0.55 : 0)
      + (sys.anti.probe ? 0.22 : 0) + (sys.anti.window ? 0.38 : 0) + (this.apuRequested ? 0.90 : 0);
    const electricalLoad = e.emergencyPower ? 0.70 + (e.avionics ? 0.35 : 0.10) + (sys.anti.probe ? 0.12 : 0) : normalLoad;
    e.loadUnits = Math.round(electricalLoad * 100) / 100;
    e.loadPct = Math.min(100, Math.round(electricalLoad / 4.5 * 100));
    const dc = this.hasElectricalPower();
    const ac = enginePower || apuPower || external;
    e.essentialBus = dc;
    e.dcBus = dc;
    e.acBus = ac;
    e.voltage = !dc ? 0 : e.ratReady && !ac
      ? 26.0 + 1.2 * (e.ratPowerPct / 100.0)
      : ac ? Math.max(26.0, 28.0 - Math.max(0, electricalLoad - 4.5) * 0.18)
      : Math.max(20.0, 25.2 - electricalLoad * 0.42);

    // Battery consumption rises with the connected electrical load.
    if (e.battery && !normalGeneration && !e.ratReady) {
      e.batteryCharge = Math.max(0, e.batteryCharge - dt * electricalLoad / 4200.0);
      if (e.batteryCharge <= 0) {
        e.battery = false;
        if (!e.ratDeployed) e.avionics = false;
        this.msg('АККУМУЛЯТОР РАЗРЯЖЕН — отключение электросистем');
      }
    } else if (e.battery && (enginePower || apuPower || external)) {
      e.batteryCharge = Math.min(1.0, e.batteryCharge + dt / 2100.0);
    }
    if (!dc && !e.ratDeployed) e.avionics = false;

    // APU uses the battery for its starter; it reaches stable speed after a short spool-up.
    if (this.apuRequested && !this.apu) {
      if (!e.battery && !external) {
        this.apuRequested = false; this.apuStartT = 0;
        this.msg('ЗАПУСК ВСУ ПРЕРВАН — нет электропитания');
      } else {
        this.apuStartT += dt;
        if (this.apuStartT >= 8.0) {
          this.apu = true; this.apuRequested = false; this.apuStartT = 8.0;
          this.msg('ВСУ вышла на рабочий режим');
          if (this.cockpitLevel < 2) {
            e.apuGen = true; e.avionics = true; air.apuBleed = true;
          }
        }
      }
    }

    // The APU continuously draws fuel while running. The model distributes
    // this small auxiliary demand across the available tanks and stops the APU
    // cleanly when no usable fuel remains.
    this.apuFuelFlowKgH = this.apu ? 115.0 : 0.0;
    if (this.apu && dt > 0) {
      let remainingApuFuel = this.apuFuelFlowKgH * dt / 3600.0;
      let burnedApuFuel = 0.0;
      for (const tankIndex of [0, 2, 1]) {
        const available = Math.max(0.0, Number(this.tk[tankIndex]) || 0.0);
        const take = Math.min(available, remainingApuFuel);
        this.tk[tankIndex] = available - take;
        remainingApuFuel -= take;
        burnedApuFuel += take;
        if (remainingApuFuel <= 1e-8) break;
      }
      this.apuFuelUsedKg += burnedApuFuel;
      if (remainingApuFuel > 1e-6) {
        this.apu = false;
        this.apuRequested = false;
        this.apuStartT = 0;
        e.apuGen = false;
        air.apuBleed = false;
        this.apuFuelFlowKgH = 0.0;
        this.msg('ВСУ ОСТАНОВЛЕНА: в баках закончилось топливо.');
      }
    }

    // Fuel boost pumps and center-tank transfer pumps are independent circuits.
    const normalElectricLoads = dc && !e.emergencyPower;
    const leftBoost = (fuel.pumpLF || fuel.pumpLA) && normalElectricLoads;
    const rightBoost = (fuel.pumpRF || fuel.pumpRA) && normalElectricLoads;
    fuel.pressureL = leftBoost ? 4.0 : (this.eng[0] > 0.5 && this.tk[0] > 0 ? 1.2 : 0.0);
    fuel.pressureR = rightBoost ? 4.0 : (this.eng[1] > 0.5 && this.tk[1] > 0 ? 1.2 : 0.0);
    fuel.transferL = fuel.centerL && normalElectricLoads && this.tk[2] > 0 ? 1.0 : 0.0;
    fuel.transferR = fuel.centerR && normalElectricLoads && this.tk[2] > 0 ? 1.0 : 0.0;
    if (fuel.transferL > 0 && this.tk[0] < this.p.fuelCap * 0.42) {
      const moved = Math.min(this.tk[2], dt * 0.35);
      this.tk[2] -= moved; this.tk[0] += moved;
    }
    if (fuel.transferR > 0 && this.tk[1] < this.p.fuelCap * 0.42) {
      const moved = Math.min(this.tk[2], dt * 0.35);
      this.tk[2] -= moved; this.tk[1] += moved;
    }
    this.fuel = Math.max(0, this.tk[0] + this.tk[1] + this.tk[2]);

    // Three hydraulic circuits: engine-driven green/yellow and electric blue.
    const hydRate = 720.0 * dt;
    const greenTarget = !this.hyd && hyd.pumpGreen && this.eng[0] > 0.65 ? 3000.0 : 0.0;
    const yellowTarget = !this.hyd && ((hyd.pumpYellow && this.eng[1] > 0.65) || (hyd.yellowElectricPump && normalElectricLoads)) ? 3000.0 : 0.0;
    const ratBlueTarget = e.ratReady ? 2500.0 * (e.ratPowerPct / 100.0) : 0.0;
    const blueTarget = ratBlueTarget > 0 ? ratBlueTarget : (!this.hyd && hyd.electricPump && normalElectricLoads ? 3000.0 : 0.0);
    hyd.ratAvailable = !!e.ratReady;
    hyd.green += clamp(greenTarget - hyd.green, -hydRate, hydRate);
    hyd.yellow += clamp(yellowTarget - hyd.yellow, -hydRate, hydRate);
    hyd.blue += clamp(blueTarget - hyd.blue, -hydRate, hydRate);
    // PTU transfers pressure between green and yellow without mixing their fluid.
    if (hyd.ptu && !this.hyd && Math.abs(hyd.green - hyd.yellow) > 450.0) {
      const transfer = Math.min(Math.abs(hyd.green - hyd.yellow) - 450.0, dt * 620.0);
      if (hyd.green < hyd.yellow) hyd.green += transfer;
      else hyd.yellow += transfer;
    }
    const mainHydraulicPressure = Math.max(hyd.green, hyd.yellow, hyd.blue);
    if (!this.hyd && mainHydraulicPressure > 700.0) {
      hyd.accumulatorPressure = Math.min(3000.0, hyd.accumulatorPressure + dt * 180.0);
    } else {
      hyd.accumulatorPressure = Math.max(0.0, hyd.accumulatorPressure - dt * 75.0);
    }
    hyd.accumulatorActive = mainHydraulicPressure < 700.0 && hyd.accumulatorPressure > 700.0;

    // Bleed air, packs and cabin pressurisation are tied to the available air sources.
    const bleed1 = air.bleed1 && this.eng[0] > 0.65;
    const bleed2 = air.bleed2 && this.eng[1] > 0.65;
    const apuBleed = air.apuBleed && this.apu;
    air.bleedPressure = bleed1 || bleed2 || apuBleed ? (bleed1 || bleed2 ? 42.0 : 35.0) : 0.0;
    const bleedAvailable = bleed1 || bleed2 || apuBleed;
    air.pack1Flow = air.pack1 && bleedAvailable ? 0.5 : 0.0;
    air.pack2Flow = air.pack2 && bleedAvailable ? 0.5 : 0.0;
    air.packFlow = air.pack1Flow + air.pack2Flow;
    air.bleedSource = bleed1 || bleed2 ? (apuBleed ? "ENGINES + APU" : "ENGINES") : (apuBleed ? "APU" : "NONE");
    air.pack1Available = !!(air.pack1 && bleedAvailable);
    air.pack2Available = !!(air.pack2 && bleedAvailable);
    const aircraftAltitude = Math.max(0, this.h + this.elev);
    const approachFactor = clamp(1.0 - this.dist / 60000.0, 0.0, 1.0);
    const scheduledCabinTarget = air.pressTarget + (air.landingAlt - air.pressTarget) * approachFactor;
    const pressurized = !this.onGround && air.packFlow > 0 && air.pressAuto && !air.outflowOpen;
    const cabinTarget = pressurized ? Math.min(scheduledCabinTarget, aircraftAltitude) : aircraftAltitude;
    const cabinRate = pressurized ? 2.2 : 18.0;
    air.cabinAlt += clamp(cabinTarget - air.cabinAlt, -dt * cabinRate, dt * cabinRate);
    air.cabinDiff = Math.max(0, aircraftAltitude - air.cabinAlt) * 0.000075;
    const ambientTemp = Number(this.wxNow && this.wxNow.temp != null ? this.wxNow.temp : 14);
    const cabinTargetTemp = air.packFlow > 0 ? 22.0 : ambientTemp;
    air.cabinTemp += clamp(cabinTargetTemp - air.cabinTemp, -dt * 0.035, dt * 0.035);

    // A selected anti-ice switch is active only when its real energy source is available.
    // Engine and wing anti-ice use bleed air; probe and window heat use electrical buses.
    air.antiStatus = {
      engine1: !!sys.anti.engine1 && bleed1,
      engine2: !!sys.anti.engine2 && bleed2,
      wing: !!sys.anti.wing && bleedAvailable,
      probe: !!sys.anti.probe && dc,
      window: !!sys.anti.window && e.acBus
    };
    air.antiActive = air.antiStatus.engine1 || air.antiStatus.engine2 || air.antiStatus.wing || air.antiStatus.probe || air.antiStatus.window;
    air.antiUnavailable =
      (sys.anti.engine1 && !air.antiStatus.engine1) ||
      (sys.anti.engine2 && !air.antiStatus.engine2) ||
      (sys.anti.wing && !air.antiStatus.wing) ||
      (sys.anti.probe && !air.antiStatus.probe) ||
      (sys.anti.window && !air.antiStatus.window);
    if (air.oxygenOn && air.cabinAlt >= 4267.0) air.oxygenDeployed = true;
  }
  startTick(dt) {
    if (!this.startReq) return;
    this.startT += dt; const t = this.startT;
    // Keep the starter sequence tied to live services: DC power, APU bleed air,
    // and boost-pump pressure for the engine currently being started.
    const startingEngine = t <= 17 ? 1 : 0;
    const fuelPressure = startingEngine === 1 ? this.systems.fuel.pressureR : this.systems.fuel.pressureL;
    const hasStarterAir = this.apu && this.systems.air.apuBleed;
    const hasStarterPower = this.hasElectricalPower();
    if (!hasStarterPower || !hasStarterAir || (t > 5 && fuelPressure < 2.0)) {
      this.eng[startingEngine] = 0;
      this.startReq = false;
      this.startT = 0;
      const reason = !hasStarterPower ? 'нет электропитания стартера'
        : !hasStarterAir ? 'нет подачи воздуха от ВСУ'
        : 'нет давления топлива от подкачивающего насоса';
      this.msg('ЗАПУСК ДВИГАТЕЛЯ ' + (startingEngine + 1) + ' ПРЕРВАН: ' + reason + '.');
      return;
    }
    if (t > 5 && t <= 17) this.eng[1] = Math.min(1, (t - 5) / 12);
    if (t > 17 && t <= 29) { this.eng[1] = 1; this.eng[0] = Math.min(1, (t - 17) / 12); }
    // На лёгком и среднем уровнях генераторы двигателей подключаются автоматически.
    // На PRO пилот подключает GEN 1 и GEN 2 отдельными переключателями.
    if (this.cockpitLevel < 2) {
      if (this.eng[0] > 0.5) this.elec.engineGen1 = true;
      if (this.eng[1] > 0.5) this.elec.engineGen2 = true;
    }
    // пушбэк: спецмашина толкает самолёт хвостом вперёд с гейта на рулёжку и разворачивает вдоль неё
    if (this.taxiOps && this.pushbackRequested && !this.pushbackDone && !this.push && this.groundOf(this.fr0)) {
      const d = this.groundOf(this.fr0).dep, next = d.route[1] || d.route[0], tail = d.push[d.push.length - 1];
      const path = chamfer(d.push.map(p => ({ x: p[0], z: p[1] })), 22);
      this.push = { path, i: 0, done: false, hf: Math.atan2(next[1] - tail[1], next[0] - tail[0]) };
      this.msg('Буксировщик начал pushback — самолёт толкают назад.');
    }
    if (this.taxiOps && this.pushbackRequested && !this.pushbackDone && !this.push) { const f = this.fr0; const departureConn = f.departureConn ?? f.conn[0]; this.push = { y1: f.big ? f.tz2 : f.tz, rot: 0, done: false, hf: departureConn < this.x ? Math.PI : 0, startPsi: this.psi }; this.msg('Буксировщик начал pushback — самолёт толкают назад.'); }
    const pb = this.push;
    if (pb && !pb.done && pb.path) {
      // хвостом вперёд вдоль траектории: нос смотрит против движения
      let step = Math.min(3, 0.6 + t * 0.5) * dt;
      while (step > 0 && pb.i < pb.path.length) {
        const q = pb.path[pb.i], dx = q.x - this.x, dz = q.z - this.yPos, d = Math.hypot(dx, dz);
        if (d <= step) { this.x = q.x; this.yPos = q.z; step -= d; pb.i++; }
        else { this.x += dx / d * step; this.yPos += dz / d * step; step = 0; }
      }
      const q = pb.path[Math.min(pb.i, pb.path.length - 1)];
      const want = pb.i < pb.path.length && Math.hypot(q.x - this.x, q.z - this.yPos) > 0.5 ? Math.atan2(this.yPos - q.z, this.x - q.x) : pb.hf;
      const turn = wrapPi(want - this.psi), max = 0.35 * dt;
      this.psi = wrapPi(this.psi + clamp(turn, -max, max));
      if (pb.i >= pb.path.length && Math.abs(wrapPi(pb.hf - this.psi)) < 0.01) { pb.done = true; this.psi = pb.hf; }
    } else if (pb && !pb.done) {
      const remaining = pb.y1 - this.yPos;
      if (Math.abs(remaining) > 0.01) this.yPos += Math.sign(remaining) * Math.min(Math.abs(remaining), Math.min(3, 0.6 + t * 0.5) * dt);
      else { pb.rot += dt / 6; const k = Math.min(1, pb.rot), e = k * k * (3 - 2 * k); this.psi = wrapPi(pb.startPsi + wrapPi(pb.hf - pb.startPsi) * e); if (k >= 1) { pb.done = true; this.psi = pb.hf; } }
    }
    if (pb && pb.done && !this.pushbackDone) { this.pushbackDone = true; this.pushbackRequested = false; }
    if (t > 29) this.eng[0] = this.eng[1] = 1;
    if (t > 29 && (!pb || pb.done)) {
      this.cold = false; this.startReq = false; this.c.taxiAuto = false;
      this.msg('Оба двигателя запущены');
      if (pb) this.msg('Тягач отцепился. Дальше рулите самостоятельно.');
      if (this.cockpitLevel < 2) {
        this.elec.engineGen1 = true; this.elec.engineGen2 = true;
        this.systems.air.bleed1 = true; this.systems.air.bleed2 = true;
      }
      this.atc('rs', this.cs + ', запуск завершён, руление разрешено.');
      if (this.taxiOps) this.setRoute(this.buildOutRoute());
    }
    else if (t > 5 && t < 5.2) this.msg('Запуск двигателя 2');
    else if (t > 17 && t < 17.2) this.msg('Запуск двигателя 1');
  }
  // ---------- трафик и схема захода ----------
  starTgt(dist) { return this.diverted || !this.starOff ? 0 : this.starOff * clamp((dist - 30000) / 40000, 0, 1); }
  addTraffic(o) { const t = Object.assign({ id: ++this.trfId, x: 0, y: 0, h: 0, v: 0, dir: 1, col: ['#c8372d', '#2b6cd4', '#e8a53a', '#2ea36b', '#8a44c8'][this.trfId % 5], gone: false }, o); this.trf.push(t); return t; }
  trafficTick(dt) {
    const tl = this.trf; if (!tl.length) return;
    for (const t of tl) {
      if (t.kind === 'land0' || t.kind === 'land1') {
        const s0 = t.kind === 'land1' ? this.rwy1.s : this.rwy0.s, r = t.tLand - this.time;
        if (r > 0) { t.x = s0 - 75 * r; t.h = Math.max(0, (s0 - t.x) * 0.0524); t.v = 75; t.y = 0; t.ground = false; }
        else { const s = -r; t.ground = true; t.h = 0; t.v = Math.max(0, 70 - 2.5 * s); t.x = s0 + 70 * Math.min(s, 28) - 1.25 * Math.min(s, 28) ** 2; t.y = s > 34 ? Math.min(60, (s - 34) * 6) : 0; if (s > 120) t.gone = true; }
        t.onRwy = t.ground && -r < 40;
      } else if (t.kind === 'cruise') { t.x += t.dir * t.v * dt; if (Math.abs(t.x - this.x) > 60000 && (t.x - this.x) * t.dir > 0) t.gone = true; }
    }
    this.trf = tl.filter(t => !t.gone);
  }
  rwyBusy(kind) { return this.trf.some(t => t.kind === kind && (t.onRwy || t.tLand > this.time - 0.001 && t.tLand - this.time < 25)); }
  pa(key, text) { this.atc('pa' + key, '🔊 Бортпроводник: ' + text); }
  paTick() {
    const fx = this.fx || {};
    if (!this.airborneOnce && this.onGround && this.lined && !this.td) this.pa('to', 'Уважаемые пассажиры, наш самолёт готов к взлёту. Пристегните ремни, приведите кресла в вертикальное положение.');
    if (this.airborneOnce && !this.onGround && this.h > 6000) this.pa('cr', 'Набор высоты завершён. Вы можете отстегнуть ремни, но рекомендуем оставаться пристёгнутыми.');
    if (this.airborneOnce && !this.diverted && this.dist < 105000 && this.dist > 60000 && this.h > 3000) this.pa('ds', 'Мы начинаем снижение. Просим занять свои места и пристегнуть ремни.');
    if (this.airborneOnce && !this.onGround && (fx.turb || 0) > 0.35) this.pa('tb' + Math.floor(this.time / 240), 'Самолёт входит в зону турбулентности. Просим всех оставаться на местах.');
    if (this.td && this.td.onDest && this.v < 25) this.pa('ar', 'Добро пожаловать в ' + this.toAp.city + '. Температура за бортом ' + Math.round((this.wx && this.wx.level ? this.wx.temp : 14)) + ' градусов. Благодарим за полёт!');
  }
  crewAudit(key) {
    const c = this.c || {}, sys = this.systems || {}, air = sys.air || {};
    const checks = [], ecam = [];
    const engines = Array.isArray(this.eng) ? this.eng : [];
    const enginesRunning = engines.length >= 2 && engines[0] > 0.5 && engines[1] > 0.5;
    const gearDown = !!c.gear && (this.gearPos || 0) > 0.9;
    const gearUp = !c.gear && (this.gearPos || 0) < 0.1;
    const warningKeys = this.warnings instanceof Set ? [...this.warnings] : [];
    const alertLines = this.alerts instanceof Set ? [...this.alerts] : [];
    const add = (ok, good, bad) => checks.push({ ok: !!ok, text: ok ? good : bad });
    const warningInfo = {
      stall: ['STALL', 'Скорость близка к режиму сваливания: проверьте скорость и энергетику полёта.'],
      over: ['OVERSPEED', 'Скорость выше допустимого ограничения модели.'],
      sink: ['SINK RATE', 'Слишком высокая вертикальная скорость снижения на малой высоте.'],
      pullup: ['PULL UP', 'Критически малая высота при быстром снижении; предупреждение требует немедленного внимания.'],
      gear: ['GEAR', 'На малой высоте перед посадкой шасси не подтверждено выпущенным.'],
      flaps: ['FLAPS', 'Конфигурация закрылков не соответствует текущему условию предупреждения.'],
      terrain: ['TERRAIN', 'Система обнаружила опасное сближение с рельефом.'],
      lowfuel: ['LOW FUEL', 'Остаток топлива ниже расчётного порога резерва модели.'],
      fuel0: ['FUEL 0', 'Топливо закончилось, доступная тяга может быть потеряна.'],
      elec: ['ELEC', 'Нет доступного нормального электропитания.'],
      elec_dc: ['DC BUS', 'Шина постоянного тока не запитана от доступных источников.'],
      elec_ac: ['AC BUS', 'Шина переменного тока не запитана от доступных источников.'],
      battery_low: ['BAT LOW', 'Заряд аккумулятора низкий, нормальный источник питания отсутствует.'],
      rat_low: ['RAT', 'Аварийная турбина выпущена, но ещё не обеспечивает требуемую мощность.'],
      rat_deployed: ['RAT DEPLOYED', 'Аварийная турбина выпущена; проверьте конфигурацию аварийного электропитания.'],
      hydreserve: ['HYD RESERVE', 'Используется резерв давления гидроаккумулятора.'],
      hydpress: ['HYD PRESS', 'Давление гидросистемы ниже порога предупреждения.'],
      bleed: ['BLEED', 'Нет подачи воздуха от двигателей/ВСУ к системе кондиционирования.'],
      cabin_alt: ['CAB ALT', 'Высота в кабине превышает порог предупреждения.'],
      oxy: ['OXY', 'Высота в кабине требует кислородной системы, но она не включена.'],
      fuelpump: ['FUEL PUMP', 'Давление топлива на одном из работающих двигателей недостаточно.']
    };
    const alertInfo = [
      ['ПОЖАР ДВИГАТЕЛЯ', 'Пожарная сигнализация двигателя активна.'],
      ['РАЗГЕРМЕТИЗАЦИЯ', 'Событие разгерметизации активно; проверьте страницу герметизации и сообщения события.'],
      ['ПОЛОСА ЗАНЯТА', 'ВПП занята: не занимайте полосу и следуйте указаниям ATC.'],
      ['ОТКАЗ ГИДРАВЛИКИ', 'Зафиксирован отказ гидравлики; доступность шасси и механизации может быть ограничена.'],
      ['ВЫСОТА В КАБИНЕ', 'Высота в кабине повышена; проверьте герметизацию и кислородную систему.'],
      ['НЕТ ПОДАЧИ ВОЗДУХА', 'Нет потока воздуха в салон; проверьте PACK и источники bleed air.'],
      ['ПРОТИВООБЛЕДЕНИТЕЛЬ', 'Система противообледенения не имеет необходимого источника питания или воздуха.'],
      ['УХОД С МАРШРУТА', 'Самолёт значительно отклонился от маршрута.'],
      ['ОТКАЗ АВТОПИЛОТА', 'Автопилот отключён из-за отказа/блокировки.'],
      ['ОТКАЗ АВТОМАТА ТЯГИ', 'Автомат тяги отключён из-за отказа/блокировки.'],
      ['АВАРИЙНОЕ ПИТАНИЕ', 'Электросеть перешла на аварийную схему с ограниченной доступной нагрузкой.'],
      ['RAT ВЫПУЩЕНА', 'RAT выпущена, но требуемая мощность ещё не достигнута.'],
      ['ДИСБАЛАНС ТОПЛИВА', 'Обнаружена разница топлива в баках; требуется контроль распределения.'],
      ['ДВИГАТЕЛЬ', 'Один из двигателей не работает.'],
      ['ОБА ДВИГАТЕЛЯ', 'Оба двигателя не работают.']
    ];
    for (const keyName of warningKeys) {
      const info = warningInfo[keyName];
      ecam.push({ source: 'WARN', code: info ? info[0] : String(keyName).toUpperCase(), text: info ? info[1] : 'Активно предупреждение симулятора: ' + keyName + '.' });
    }
    for (const line of alertLines) {
      const info = alertInfo.find(([prefix]) => line.includes(prefix));
      ecam.push({ source: 'ECAM', code: line, text: info ? info[1] : 'Активно сообщение системы: ' + line });
    }
    // Снимок фактических системных показаний для разбора экипажем.
    // Это диагностические данные, а не новые аварийные пороги или команды управления.
    const addData = (code, value, unit, note = '') => {
      const shown = value == null || (typeof value !== 'string' && !Number.isFinite(Number(value))) ? 'НЕТ ДАННЫХ' : String(value) + (unit || '');
      ecam.push({ source: 'DATA', code, text: shown + (note ? ' — ' + note : '') });
    };
    addData('ЭЛЕКТРОПИТАНИЕ', this.elec && this.elec.voltage != null ? this.elec.voltage : null, ' В',
      this.elec ? (this.hasElectricalPower() ? 'доступно' : 'доступность ограничена/отсутствует') : 'состояние шины не передано');
    addData('АККУМУЛЯТОР', this.elec && this.elec.batteryCharge != null ? Math.round(this.elec.batteryCharge * 100) : null, '%',
      this.elec ? (this.elec.battery ? 'включён' : 'выключен') : '');
    if (sys.hyd) {
      addData('ГИДРАВЛИКА GREEN', sys.hyd.green, '');
      addData('ГИДРАВЛИКА YELLOW', sys.hyd.yellow, '');
      addData('ГИДРАВЛИКА BLUE', sys.hyd.blue, '',
        sys.hyd.accumulatorActive ? 'активен резерв гидроаккумулятора' : '');
    } else addData('ГИДРАВЛИКА', null, '', 'данные системы не переданы');
    if (sys.fuel) {
      addData('ДАВЛЕНИЕ ТОПЛИВА L/R', sys.fuel.pressureL != null && sys.fuel.pressureR != null
        ? Math.round(sys.fuel.pressureL) + ' / ' + Math.round(sys.fuel.pressureR) : null, '');
      addData('ПЕРЕКАЧКА ТОПЛИВА L/R', sys.fuel.transferL != null && sys.fuel.transferR != null
        ? Math.round(sys.fuel.transferL) + ' / ' + Math.round(sys.fuel.transferR) : null, '');
    }
    if (air) {
      addData('ВЫСОТА В КАБИНЕ', air.cabinAlt, ' м');
      addData('ПЕРЕПАД ДАВЛЕНИЯ', air.cabinDiff, '');
      addData('PACK FLOW', air.packFlow, '');
      addData('BLEED 1 / 2', air.bleed1 != null && air.bleed2 != null
        ? (air.bleed1 ? 'ON' : 'OFF') + ' / ' + (air.bleed2 ? 'ON' : 'OFF') : null, '');
      addData('PACK 1 / 2', air.pack1 != null && air.pack2 != null
        ? (air.pack1 ? 'ON' : 'OFF') + ' / ' + (air.pack2 ? 'ON' : 'OFF') : null, '');
    }
    addData('ДВИГАТЕЛИ', engines.length >= 2
      ? (engines[0] > 0.5 ? '№1 работает' : '№1 остановлен') + ' / ' + (engines[1] > 0.5 ? '№2 работает' : '№2 остановлен')
      : null, '');
    addData('ШАССИ', this.gearPos, '', c.gear ? 'команда выпуска' : 'команда уборки');
    addData('ЗАКРЫЛКИ', this.flapAct, '', 'фактическое положение; команда ' + String(c.flaps));
    if (key === 'preflight' || key === 'pushback' || key === 'pushbackDone') {
      add(engines.length >= 2, 'Данные обоих двигателей доступны.', 'Нет полных данных по двум двигателям.');
      add((this.fuel || 0) > 0, 'Топливо присутствует: ' + Math.round(this.fuel) + ' кг.', 'Топливо отсутствует или данные недоступны.');
      add(!warningKeys.includes('fuel0'), 'Нет предупреждения FUEL 0.', 'Есть предупреждение FUEL 0.');
      add(!!(sys.elec && sys.elec.battery), 'Аккумулятор включён.', 'Аккумулятор выключен.');
    } else if (key === 'taxi' || key === 'lineup') {
      add(enginesRunning, 'Оба двигателя работают.', 'Проверьте запуск обоих двигателей.');
      add(!!c.brake || this.v < 1, 'Тормоза включены / самолёт почти неподвижен.', 'Самолёт движется, а тормоза не отмечены включёнными.');
      add(Number(c.flaps) > 0, 'Закрылки выпущены на ' + c.flaps + '.', 'Закрылки не выпущены.');
      add(gearDown, 'Шасси выпущено.', 'Положение шасси не подтверждено выпущенным.');
    } else if (key === 'initialClimb' || key === 'climb') {
      add(enginesRunning, 'Оба двигателя работают.', 'Проверьте показания двигателей.');
      add(gearUp, 'Шасси убрано.', 'Шасси не подтверждено убранным.');
    } else if (key === 'cruise') {
      add(enginesRunning, 'Оба двигателя работают.', 'Проверьте показания двигателей.');
      add((this.fuel || 0) > (this.p ? this.p.fuelCap * 0.05 : 0), 'Остаток топлива: ' + Math.round(this.fuel) + ' кг.', 'Остаток топлива очень мал или данные недоступны.');
      add(!!air.pressAuto, 'Автоматическое управление давлением включено.', 'Автоматическое управление давлением выключено.');
      add(!!air.pack1 && !!air.pack2, 'PACK 1 и PACK 2 включены.', 'Проверьте PACK 1 / PACK 2.');
    } else if (key === 'descent' || key === 'approach') {
      add(enginesRunning, 'Оба двигателя работают.', 'Проверьте показания двигателей.');
      add(!!air.pressAuto, 'Автоматическое управление давлением включено.', 'Автоматическое управление давлением выключено.');
      add(!warningKeys.includes('fuel0') && !warningKeys.includes('lowfuel'), 'Нет предупреждения о низком топливе.', 'Есть предупреждение о низком топливе.');
      if (key === 'approach') add(gearDown || !c.gear, gearDown ? 'Шасси выпущено.' : 'Шасси пока убрано; сверяйте момент выпуска с процедурой.', 'Шасси не выпущено.');
    } else if (key === 'landing' || key === 'taxiIn' || key === 'parking') {
      add(!!this.onGround, 'Самолёт находится на земле.', 'Самолёт ещё не подтверждён на земле.');
      add((this.v || 0) < 35, 'Скорость снижена: ' + Math.round(this.v || 0) + ' м/с.', 'Скорость ещё высокая для завершения наземных процедур.');
    }
    if (air && this.airborneOnce) {
      if (air.cabinAlt > 3000) ecam.push({ source: 'ECAM', code: 'CABIN ALTITUDE', text: 'Высота в кабине ' + Math.round(air.cabinAlt) + ' м превышает порог 3000 м.' });
      if (air.packFlow <= 0 && (this.h + this.elev) > 3000) ecam.push({ source: 'ECAM', code: 'PACK FLOW', text: 'Поток воздуха в салон отсутствует на высоте более 3000 м.' });
      if (air.antiUnavailable) ecam.push({ source: 'ECAM', code: 'ANTI-ICE', text: 'Противообледенение недоступно: нет требуемого источника воздуха или питания.' });
    }
    if (sys.hyd && this.airborneOnce && sys.hyd.accumulatorActive) ecam.push({ source: 'ECAM', code: 'HYD RESERVE', text: 'Работает резерв гидроаккумулятора.' });
    // Подсказки экипажу: причина, соответствующая страница/группа индикации
    // и что именно сверить. Никакие переключатели автоматически не меняются.
    const guidance = [
      { match: /ПОЖАР ДВИГАТЕЛЯ|ДВИГАТЕЛЬ|ОБА ДВИГАТЕЛЯ|ENGINE|FUEL PUMP/i, page: 'ENG / FIRE', cause: 'Сигнал связан с двигателем или его подачей топлива.', inspect: 'Сверьте индикацию обоих двигателей, топливное давление и сообщения системы.' },
      { match: /РАЗГЕРМЕТИЗАЦИЯ|ВЫСОТА В КАБИНЕ|CABIN ALT|OXY|PACK FLOW|BLEED|НЕТ ПОДАЧИ ВОЗДУХА|PACK 1|PACK 2/i, page: 'AIR / PRESS', cause: 'Возможна проблема с подачей воздуха или поддержанием давления в кабине.', inspect: 'Сверьте CAB ALT, перепад давления, PACK 1/2, BLEED и состояние кислородной системы.' },
      { match: /ГИДРАВЛИК|HYD|RAT/i, page: 'HYD / ELEC', cause: 'Сообщение относится к давлению гидросистемы или резервному питанию.', inspect: 'Сверьте GREEN, YELLOW, BLUE, давление аккумулятора и статус RAT.' },
      { match: /ЭЛЕКТРО|ELEC|DC BUS|AC BUS|BAT LOW|АВАРИЙНОЕ ПИТАНИЕ/i, page: 'ELEC', cause: 'Возможна потеря нормального источника питания или отключение шины.', inspect: 'Сверьте напряжение, заряд батареи, генераторы, DC/AC BUS и аварийную шину.' },
      { match: /ТОПЛИВ|FUEL|ДИСБАЛАНС/i, page: 'FUEL', cause: 'Сообщение связано с остатком, давлением или распределением топлива.', inspect: 'Сверьте общий остаток, баки, давление насосов и баланс топлива.' },
      { match: /ANTI-ICE|ПРОТИВООБЛЕДЕНИТЕЛЬ/i, page: 'ANTI-ICE / AIR', cause: 'Система не подтверждает доступность требуемого источника питания или воздуха.', inspect: 'Сверьте доступность bleed air и электрического питания противообледенения.' },
      { match: /ПОЛОСА ЗАНЯТА|УХОД С МАРШРУТА|АВТОПИЛОТ|АВТОМАТА ТЯГИ/i, page: 'FMA / NAV / ATC', cause: 'Сообщение относится к траектории, автоматике или занятости ВПП.', inspect: 'Сверьте режимы автоматики, навигационные отклонения и указания диспетчера.' },
      { match: /STALL|OVERSPEED|SINK RATE|PULL UP|GEAR|FLAPS|TERRAIN/i, page: 'PFD / WARNING', cause: 'Сработало предупреждение параметров полёта или конфигурации.', inspect: 'Сверьте скорость, высоту, вертикальную скорость, конфигурацию и внешние условия.' }
    ];
    for (const item of ecam) {
      const code = String(item.code || '');
      const hint = guidance.find(g => g.match.test(code) || g.match.test(String(item.text || '')));
      item.page = hint ? hint.page : (item.source === 'DATA' ? 'SYSTEM DATA' : 'ECAM / STATUS');
      item.cause = hint ? hint.cause : 'Симулятор зарегистрировал это сообщение; точная причина требует сверки исходных показаний.';
      item.inspect = hint ? hint.inspect : 'Сверьте исходное сообщение и соответствующую индикацию; не меняйте конфигурацию только по этой подсказке.';
      item.action = 'Только проверить — управление самолётом не изменяется.';
    }
    const failed = checks.filter(x => !x.ok).length;
    return { checks, failed, status: failed || ecam.length ? 'ТРЕБУЕТ ПРОВЕРКИ' : 'ПОКАЗАНИЯ В НОРМЕ', ecam, ecamCount: ecam.length, ecamStatus: ecam.length ? 'АКТИВНЫЕ СООБЩЕНИЯ' : 'АКТИВНЫХ СООБЩЕНИЙ НЕТ', changes: (this.ecamChanges || []).slice(-5) };
  }
  updateEcamMonitor() {
    if (!this.copilot) return;
    const audit = this.crewAudit('monitor');
    // DATA — непрерывные измерения, а не предупреждения; сравниваем только события.
    const current = new Map();
    for (const item of audit.ecam) {
      if (item.source === 'DATA') continue;
      const id = String(item.source || 'SYS') + ':' + String(item.code || item.text || 'MESSAGE');
      current.set(id, item);
    }
    const previous = this.ecamPrevious || new Set();
    for (const [id, item] of current) {
      if (!previous.has(id)) this._ecamChange('НОВОЕ СООБЩЕНИЕ: ' + id + '. ' + String(item.page || 'ECAM / STATUS') + '. Проверьте первичную индикацию.');
    }
    for (const id of previous) {
      if (!current.has(id)) this._ecamChange('СООБЩЕНИЕ СНЯТО: ' + id + '. Повторно сверьте параметры; исчезновение текста само по себе не подтверждает устранение причины.');
    }
    this.ecamPrevious = new Set(current.keys());
  }
  _ecamChange(text) {
    const entry = { t: this.time, text };
    this.ecamChanges.push(entry);
    if (this.ecamChanges.length > 8) this.ecamChanges.shift();
    this.msgs.push({ t: this.time, text: '🎧 Второй пилот: ' + text });
    if (this.msgs.length > 12) this.msgs.shift();
  }
  atcTick() {
    this.paTick();
    this.updateEcamMonitor();
    this.trafficTick(1 / 60);
    // Этапные переговоры PF/PM и ATC. Только радио-сообщения: команды системам
    // не отправляются, состояние управления и модель полёта не изменяются.
    const stage = (key, text, title, question, confirm, response) => {
      if (this.atcDone['crewStage_' + key] || this.crewStageDone[key]) return;
      // Не пропускаем диалог следующего этапа, пока экипаж не подтвердил текущий.
      if (this.copilot && this.crewDialogue && this.crewDialogue.key !== key) return;
      this.atc('crewStage_' + key, text);
      if (this.copilot && !this.crewDialogue) {
        this.crewDialogue = { key, title, question, confirm, response, audit: this.crewAudit(key) };
        this.msgs.push({ t: this.time, text: '🎧 Второй пилот: ' + question });
      }
    };
    if (this.cold && this.onGround && this.gate && this.gate.done)
      stage('preflight', 'Второй пилот: Начинаем подготовку кабины.', 'Подготовка кабины', 'Маршрут, запас топлива, масса и центровка проверены?', 'Подтверждаю проверку подготовки кабины.', 'Переходим к следующему этапу.');
    if (this.pushbackRequested || (this.push && !this.push.done))
      stage('pushback', 'Диспетчер: Буксировка разрешена.', 'Pushback', 'Стояночный тормоз отпущен по команде, зона буксировки свободна?', 'Подтверждаю готовность к буксировке.', 'Контролируем завершение pushback.');
    if (this.pushbackDone)
      stage('pushbackDone', 'Второй пилот: Буксировка завершена.', 'После pushback', 'Буксировщик отсоединён, зона вокруг самолёта свободна?', 'Подтверждаю завершение буксировки.', 'Готовимся к рулению.');
    if (this.onGround && !this.airborneOnce && !this.td && this.guide && this.guide.label)
      stage('taxi', 'Второй пилот: Начинаем руление.', 'Руление', 'Маршрут руления понятен, тормоза и управление проверены?', 'Подтверждаю готовность к рулению.', 'Следуем по маршруту и контролируем обстановку.');
    if (this.onGround && !this.airborneOnce && this.lined && !this.td)
      stage('lineup', 'Второй пилот: Подходим к исполнительному.', 'Перед взлётом', 'Полоса и направление проверены, конфигурация взлёта установлена?', 'Подтверждаю проверку перед взлётом.', 'Ожидаем разрешение диспетчера и контролируем параметры.');
    if (this.airborneOnce && !this.onGround && this.h < 1500)
      stage('initialClimb', 'Второй пилот: Начальный набор.', 'Начальный набор', 'Положительный набор подтверждён, параметры двигателей в норме?', 'Подтверждаю параметры начального набора.', 'Продолжаем набор.');
    if (this.airborneOnce && !this.onGround && this.h >= 1500 && this.h < 6000)
      stage('climb', 'Диспетчер: Продолжайте набор по маршруту.', 'Набор высоты', 'Высота и вертикальная скорость контролируются, отклонений нет?', 'Подтверждаю контроль набора.', 'Продолжаем по разрешённому профилю.');
    if (this.airborneOnce && !this.onGround && this.h >= 6000 && this.dist > 120000)
      stage('cruise', 'Второй пилот: Крейсерский этап.', 'Крейсерский полёт', 'Топливо, маршрут и основные системы проверены?', 'Подтверждаю крейсерскую проверку.', 'Продолжаем полёт по маршруту.');
    if (this.airborneOnce && !this.onGround && this.dist <= 120000 && this.dist > 45000 && !this.diverted)
      stage('descent', 'Диспетчер: Начинайте снижение к аэродрому назначения.', 'Снижение', 'ATIS получен, давление и план снижения сверены?', 'Подтверждаю подготовку к снижению.', 'Начинаем подготовку к заходу.');
    if (this.airborneOnce && !this.onGround && this.dist <= 45000 && this.dist > 9000 && !this.diverted)
      stage('approach', 'Второй пилот: Подготовка к заходу.', 'Заход на посадку', 'Посадочная полоса, скорость, конфигурация и карта захода проверены?', 'Подтверждаю проверку перед заходом.', 'Контролируем стабилизацию захода.');
    if (this.td && this.td.onDest)
      stage('landing', 'Второй пилот: Посадка выполнена.', 'После посадки', 'Самолёт замедлился, полоса освобождается безопасно?', 'Подтверждаю контроль после посадки.', 'Переходим к рулению на стоянку.');
    if (this.td && this.td.onDest && this.v < 25)
      stage('taxiIn', 'Диспетчер: Освободите полосу и следуйте на стоянку.', 'Руление после посадки', 'Полоса освобождена, маршрут до стоянки понятен?', 'Подтверждаю готовность к рулению на стоянку.', 'Следуем к месту стоянки.');
    if (this.parked)
      stage('parking', 'Второй пилот: Стоянка достигнута.', 'Завершение рейса', 'Самолёт остановлен, стояночная процедура проверена?', 'Подтверждаю завершение рейса.', 'Рейс завершён. Записываем результаты.');

    if (this.airborneOnce && !this.diverted && !this.ev && this.c.apOn && this.c.apAlt >= 6000 && Math.abs(this.c.apAlt - this.h) < 150 && this.dist > 160000 && this.hopt - this.c.apAlt >= 600 && this.c.apAlt + 600 <= this.ceilLim - 300) {
      const na = Math.round((this.c.apAlt + 600) / 100) * 100; this.atc('sc' + this.scN, this.cs + ', разрешаю набор эшелона ' + na + ' м.'); this.scN++;
      if (this.assist.auto) this.c.apAlt = na;
    }
    if (this.diverted && (this.trf.length || this.hold)) { this.trf = []; this.hold = null; this.starOff = 0; }
    const w = this.wx || { dir: 0, spd: 0 }, c = this.c, dist = this.dist, cs = this.cs;
    const wind = Math.round(w.dir / 10) * 10 + '° ' + Math.round(w.spd) + ' м/с';
    const rw = String(Math.round(((((this.brg || 0) + this.tf.a / DEG) % 360 + 360) % 360) / 10) || 36).padStart(2, '0');
    const externalRunway = this.externalRunway || {};
    if (!this.airborneOnce && this.onGround && externalRunway.depBusy) {
      this.clrTo = false;
      this.atc('visualBotDepBusy', cs + ', полоса занята бортом, ожидайте освобождения.');
    }
    if (this.holdTo && !this.atcDone.hto && this.onGround && !this.airborneOnce && this.guide && this.guide.label === 'Выезд на ВПП' && Math.abs(this.yPos) < 190) { this.atc('hto', cs + ', ' + this.fromAp.id + ' вышка, остановитесь перед полосой, на посадке борт.'); this.clrTo = false; this.addTraffic({ kind: 'land0', tLand: this.time + 55 }); }
    if (!this.clrTo && !this.airborneOnce) {
      const lt = this.trf.find(t => t.kind === 'land0');
      const simulatedTrafficClear = !lt || (this.time > lt.tLand + 38 && !this.rwyBusy('land0'));
      if (simulatedTrafficClear && !externalRunway.depBusy) {
        this.clrTo = true;
        this.atc('rel', cs + ', полоса свободна, занимайте полосу и взлёт разрешаю.');
      }
    }
    if (!this.airborneOnce && this.onGround && this.lined && !this.td) {
      if (this.clrTo) this.atc('to', cs + ', ' + this.fromAp.id + ' вышка, ветер ' + wind + ', полоса свободна, взлёт разрешён.');
    }
    if (this.onGround && !this.airborneOnce && !this.clrTo && this.onRunway(this.x, this.yPos)) { this.incident('incur', 'Взлёт без разрешения', 12, 999); }
    if (this.onGround && !this.airborneOnce && this.trf.some(t => t.kind === 'land0' && t.ground && Math.abs(t.x - this.x) < 45 && Math.abs(t.y - this.yPos) < 40)) { this.finish('crash', 'Столкновение с садящимся самолётом на полосе.'); return; }
    // схема прибытия
    if (this.airborneOnce && dist < 115000 && dist > 70000 && !this.diverted && !this.ev) { const side = this.starOff > 0 ? 'справа' : 'слева'; this.atc('star', cs + ', схема прибытия ' + this.toAp.id + '-1A, точка IAF ' + side + ' от оси, затем ILS полоса ' + rw + '.'); }
    if (this.airborneOnce && !this.diverted && !this.ev && !this.hold) {
      if (this.holdPlan && !this.atcDone.holdS && dist < 76000 && dist > 64000 && this.h > 2400) {
        this.atcDone.holdS = 1; this.hold = { laps: 1, turned: 0, last: this.psi, t0: this.time };
        const eta = this.time + 205 + dist / 110;
        this.addTraffic({ kind: 'land1', tLand: eta - 170 });
        this.atc('holdA', cs + ', вы номер 2 на посадку, ожидайте над точкой, один правый круг.');
      } else if (this.aheadPlan && !this.atcDone.ahead && !this.holdPlan && dist < 95000 && dist > 70000) {
        this.atcDone.ahead = 1; this.addTraffic({ kind: 'land1', tLand: Math.max(this.time + 100, this.time + dist / 110 - 160) });
        this.atc('aheadA', cs + ', вы номер 2 на посадку, впереди борт на прямой.');
      }
    }
    if (this.hold) {
      const hd = this.hold; hd.turned += wrapPi(this.psi - hd.last); hd.last = this.psi;
      if (this.c.apOn && this.c.apAlt < 3000) this.c.apAlt = 3000;
      if (hd.turned >= (2 * Math.PI * hd.laps - 0.35) || this.time - hd.t0 > 420 || this.dist < 40000) {
        this.hold = null; if (this.autoDescDone && this.c.apOn) this.c.apAlt = APPR_ALT;
        this.atc('holdE', cs + ', ожидание закончено, выходите на заход, ILS полоса ' + rw + '.');
      }
    }
    if (this.cruiseTrf && this.airborneOnce && !this.diverted && !this.atcDone.cr && this.h > 5000 && dist > 150000 && this.x > 90000 && !this.ev) {
      this.atcDone.cr = 1; const dh = (this.rnd() < 0.5 ? -1 : 1) * 600, side = this.rnd() < 0.5 ? -1 : 1;
      this.addTraffic({ kind: 'cruise', x: this.x + 45000, y: this.yPos + side * (3500 + this.rnd() * 1500), h: this.h + dh, v: 235, dir: -1 });
      this.atc('cr', cs + ', встречный борт ' + (side > 0 ? 'справа' : 'слева') + ', ' + (dh > 0 ? 'выше' : 'ниже') + ' на 600 метров, сохраняйте эшелон.');
    }
    if (this.airborneOnce && this.h > 300 && dist > 60000) this.atc('dep', cs + ', набор разрешён, следуйте по маршруту.');
    const clsd = this.closedIds.has(this.toAp.id) && !this.diverted;
    if (clsd && this.airborneOnce && dist < 150000 && dist > 5000) this.atc('cl1', cs + ', ' + this.toAp.id + ' ЗАКРЫТ. Заход и посадка запрещены. Выберите запасной аэродром (кнопка ЗАПАСНЫЕ).');
    if (clsd && this.airborneOnce && dist < 60000 && dist > 5000) this.atc('cl2', cs + ', повторяю: ' + this.toAp.id + ' закрыт, разрешение на посадку НЕ ДАНО. Следуйте на запасной.');
    if (clsd && this.airborneOnce && dist < 20000 && dist > 3000) this.atc('cl3', cs + ', посадку не разрешаю! Аэропорт закрыт. Немедленно на запасной, иначе уход на второй круг.');
    if (this.airborneOnce && dist < 120000 && dist > 60000 && !this.diverted && !this.hold && !clsd) this.atc('desc', cs + ', ' + this.toAp.id + ' подход, снижайтесь, ожидайте заход.');
    if (this.airborneOnce && dist < 45000 && dist > 5000 && !this.diverted && !clsd) this.atc('app', cs + ', выход на посадочную прямую, ветер ' + wind + ', видимость ' + Math.round(((this.wx && this.wx.visD) || 10000) / 100) / 10 + ' км.');
    if (this.airborneOnce && dist < 9000 && dist > 0 && this.h < 900 && !this.onGround && !this.diverted && !this.rwyBlocked && !clsd) {
      if (externalRunway.arrBusy) {
        this.atc('visualBotArrBusy', cs + ', полоса занята другим бортом. Выполняйте уход на второй круг.');
        if (!this.ga) this.goAround();
      } else this.atc('ldg', cs + ', полоса свободна, посадку разрешаю.');
    }
    // Экипажные callout-реплики для игрового тренажёра. Они только выводят радио-субтитры
    // и не переключают системы, не меняют управление и не влияют на динамику полёта.
    if (this.copilot) {
      if (this.onGround && !this.airborneOnce && this.ias >= 41.2 && this.ias < this.v1 - 1) this.atc('co80', 'Второй пилот: Восемьдесят узлов.');
      if (this.onGround && !this.airborneOnce && this.ias >= this.v1 && this.ias < this.vr - 1) this.atc('coV1', 'Второй пилот: V1.');
      if (this.onGround && !this.airborneOnce && this.ias >= this.vr - 1 && this.ias > 40) this.atc('co1', 'Второй пилот: Ротейт.');
      if (this.airborneOnce && !this.onGround && this.h > 5 && this.vs > 2 && this.h < 80) {
        this.atc('co2', 'Второй пилот: Положительный набор.');
        this.atc('coGear', 'Второй пилот: Шасси убрать.');
      }
      if (this.airborneOnce && !this.onGround && this.h >= 3048) this.atc('co10k', 'Второй пилот: Проходим десять тысяч футов.');
      if (this.airborneOnce && !this.onGround && this.dist < 30000 && this.dist > 18000 && this.h < 4500 && this.h > 900) this.atc('coApp', 'Второй пилот: Проверка перед заходом.');
      if (this.airborneOnce && !this.onGround && this.dist < 14000 && this.h < 900 && this.h > 300 && this.vs < 0) this.atc('co500', 'Второй пилот: Пятьсот футов.');
      if (this.airborneOnce && !this.onGround && this.dist < 8000 && this.h < 130 && this.h > 40 && this.vs < 0) this.atc('co3', 'Второй пилот: Сто футов.');
    }
    if (this.td && this.v < 60 && !this.evacOn && !needEvac(this)) this.atc('vac', cs + ', освободите полосу, на стоянку следуйте за машиной.');
    if (this.diverted) this.atc('div', cs + ', следуйте на запасной, заход разрешён.');
  }
  msg(t) { this.msgs.push({ t: this.time, text: t }); if (this.msgs.length > 6) this.msgs.shift(); }
  incident(key, text, weight, cd = 20) {
    if (this._cooldown[key] && this.time - this._cooldown[key] < cd) return;
    this._cooldown[key] = this.time;
    this.incidents.push({ key, text, weight });
    this.msg(text);
  }

  // ---------- вспомогательные расчёты ----------
  get dist() { // до порога вдоль оси; на манёвре векторения — длина оставшегося пути
    const d0 = this.D - this.x; if (!this.vecLeg) return d0;
    const T = this.vecT(); return Math.max(d0, Math.hypot(T.x - this.x, T.y - this.yPos) + (this.D - T.x));
  }
  vecT() { return this.vecLeg === 1 ? { x: this.D - 48000, y: 0 } : { x: this.D - 32000, y: 0 }; }
  // выбор манёвра выхода на посадочную прямую: 0 — обычный заход, 1 — отворот назад, 2 — прямо к точке IAF
  // старт в воздухе на оси ВПП назначения (сюжетные миссии): dist — м до порога, h — высота над полосой, v — скорость, schedule — [{t, id}] ЧП по времени
  startAir(o) {
    const c = this.c;
    this.airborneOnce = true; this.onGround = false; this.cold = false; this.eng = [1, 1]; this.evq = [];
    this.rwy0 = { s: -1e7, e: -1e7 + 10 }; this.fr0 = frameOf(-1e7, 10); this.rebased = true;
    const e1 = this.world[1].ap.elev; if (e1 !== undefined) { this.elevA = e1; this.elev = e1; }
    this.arrFrame(this.world[1], true);
    this.x = this.D - o.dist; this.yPos = 0; this.psi = 0; this.vecLeg = 0; this.vecApp = false; c.appr = false; this.apprCap = false; this.hold = null;
    this.h = o.h; this.v = o.v; this.gearPos = o.gear ? 1 : 0; c.gear = !!o.gear; c.flaps = o.flaps || 0; this.flapAct = o.flaps || 0; this.flaps0 = o.flaps || 0;
    this.theta = o.theta == null ? 0.03 : o.theta; c.brake = false; c.thr = c.t1 = c.t2 = o.thr == null ? 0.5 : o.thr;
    {   // предварительная балансировка тяги на заданной скорости (20 с), затем возвращаем исходную высоту и положение
      const t0 = this.time, s0 = this.simTime;
      for (let i = 0; i < 600; i++) {
        const t = clamp(c.thr + (o.v - this.v) * 0.0016, 0.05, 1); c.thr = c.t1 = c.t2 = t;
        this.step(1 / 30);
        this.h = o.h; this.x = this.D - o.dist; this.yPos = 0; this.psi = 0;
      }
      this.time = t0; this.simTime = s0; this.v = o.v;
    }
    this.storyEv = (o.schedule || []).map(q => ({ t: q.t, id: q.id, fired: false })); this.airStart = true; this.taxiOps = false; this.cold = false; this.push = null;
    this.msg('Вы в воздухе: ' + Math.round(o.dist / 1000) + ' км до полосы, высота ' + Math.round(o.h) + ' м');
  }
  vecSet() {
    const iaf = this.D - 32000;
    this.vecLeg = this.x > iaf - 2500 ? 1 : (Math.abs(this.yPos) > 3500 || Math.abs(this.psi) > 1.0 ? 2 : 0);
    if (this.vecLeg) { this.hold = null; this.c.appr = false; this.apprCap = false; }
  }
  get heading() { return (((this.brg + (this.tf.a + this.psi) / DEG) % 360) + 360) % 360; }
  get locAfter() { return this.toAp.gen ? this.origTo.id : this.toAp.id; }
  get range() { return Math.hypot(this.D - this.x, this.yPos); }
  get ias() { return this.v * Math.sqrt(atmos(this.h + this.elev, this.dISA).sigma); }
  get vs() { return this.v * Math.sin(this.gamma); }
  get mach() { return this.v / atmos(this.h + this.elev, this.dISA).a; }
  get ceilLim() { const base = this.eng[0] + this.eng[1] < 1.5 ? Math.round(this.p.ceiling * 0.6 / 100) * 100 : this.p.ceiling; return this.fx.noRetract ? Math.min(base, 4200) : base; }
  get engCount() { return (this.eng[0] > 0.01 ? 1 : 0) + (this.eng[1] > 0.01 ? 1 : 0); }
  minSpd() { return 1.22 * stallIAS(this.mass, this.c.flaps, this.p.S) + 4; }
  get flapIdx() { return Math.round(this.flapAct); }

  aero() {
    const p = this.p, c = this.c;
    const A = atmos(this.h + this.elev, this.dISA);
    const v = this.v;
    this.A = A;
    const q = 0.5 * A.rho * v * v;
    const M = v / A.a;
    const dcl = lerpTab(FLAP_DCL, this.flapAct), cdf = lerpTab(FLAP_CD, this.flapAct), as = lerpTab(FLAP_AS, this.flapAct) * (1 - 0.1 * this.fx.ice) - 0.04 * this.frost;
    const alpha = this.onGround ? this.theta : this.theta - this.gamma;
    let CL;
    if (alpha <= as) CL = CL0 + dcl + CLA * alpha;
    else CL = Math.max(0.35, CL0 + dcl + CLA * as - 6 * (alpha - as));
    const spoil = c.brake;
    if (spoil) CL *= this.onGround ? 0.35 : 0.92;
    let CD = p.cd0 + cdf + 0.022 * this.gearPos + (spoil && !this.onGround ? 0.03 : 0) + (this.onGround && spoil ? 0.05 : 0)
      + 0.02 * this.fx.ice + this.K * CL * CL * (1 - 0.5 * Math.exp(-Math.max(0, this.h) / (0.5 * Math.sqrt(p.S * p.ar)))) + (M > p.cruiseM - 0.01 ? 12 * (M - p.cruiseM + 0.01) ** 2 : 0);
    const wk = this.wreck.parts, lost = (wk.tipL || 0) + (wk.tipR || 0) + 2.5 * ((wk.wingL || 0) + (wk.wingR || 0)) + 0.5 * ((wk.nose || 0) + (wk.tail || 0));
    if (lost) { CL *= Math.max(0.6, 1 - 0.035 * lost); CD += 0.012 * lost; }
    if (this.frost) { CL *= 1 - 0.16 * this.frost; CD += 0.012 * this.frost; }
    this.q = q; this.alpha = alpha; this.alphaS = as; this.CL = CL; this.CD = CD;
    this.L = q * p.S * CL; this.Dr = q * p.S * CD;
    this.Tavail = this.fuel > 0 ? p.T0 * Math.pow(A.sigma, 0.85) * (1 - 0.35 * M) * (this.eng[0] + this.eng[1]) / 2 * (1 - 0.08 * this.fx.ice) * (this.flex && this.eng[0] + this.eng[1] > 1.99 ? 1 - 0.14 * clamp((900 - this.h) / 300, 0, 1) : 1) : 0;
    this.Tavail *= 1 - 0.45 * (this.fx.ash || 0);
    this.stallWarn = !this.onGround && alpha > as - 2.2 * DEG;
    this.stalled = !this.onGround && alpha > as;
    this.clmaxNow = CL0 + dcl + CLA * as;
  }

  // ---------- автоматика ----------
  setFlaps(n) {
    const c = this.c;
    n = clamp(n, 0, 4);
    const hydState = this.systems ? this.systems.hyd : null;
    const hydraulicPressure = hydState ? Math.max(hydState.green, hydState.yellow, hydState.accumulatorPressure || 0) : 3000.0;
    const reserveHydAvailable = !!hydState && hydraulicPressure >= 700.0 && (hydraulicPressure === (hydState.accumulatorPressure || 0) || Math.max(hydState.green, hydState.yellow) < 700.0);
    if (((this.hyd && !reserveHydAvailable) || this.fx.flapJam || hydraulicPressure < 700.0) && n !== c.flaps) {
      if (this.time - this.flapMsgT > 3) {
        this.msg(this.fx.flapJam || (this.hyd && !reserveHydAvailable) ? 'Закрылки заклинило — нет резервного давления гидравлики' : 'Закрылки: недостаточное давление гидравлики');
        this.flapMsgT = this.time;
      }
      return false;
    }
    if (n > c.flaps) {
      const lim = this.p.flapLim[n];
      if (this.ias > lim) {
        if (this.time - this.flapMsgT > 3) { this.msg('Закрылки: слишком быстро (≤ ' + Math.round(lim * 3.6) + ' км/ч)'); this.flapMsgT = this.time; }
        return false;
      }
    }
    if (n !== c.flaps && hydState && Math.max(hydState.green, hydState.yellow) < 700.0 && hydState.accumulatorPressure > 700.0) {
      hydState.accumulatorPressure = Math.max(0.0, hydState.accumulatorPressure - Math.abs(n - c.flaps) * 650.0);
      hydState.accumulatorActive = hydState.accumulatorPressure > 700.0;
    }
    c.flaps = n; return true;
  }
  setGear(down) {
    const c = this.c;
    if (down === c.gear) return true;
    const hydState = this.systems ? this.systems.hyd : null;
    const gearHydPressure = hydState ? Math.max(hydState.green, hydState.yellow, hydState.blue * 0.65, hydState.accumulatorPressure || 0) : 3000.0;
    const reserveHydAvailable = !!hydState && gearHydPressure >= 700.0 && (hydState.blue > 700.0 || (hydState.accumulatorPressure || 0) > 700.0);
    if (down && ((this.hyd && !reserveHydAvailable) || this.fx.gearStuck || gearHydPressure < 700.0) && !this.altGear) {
      if (this.time - this.flapMsgT > 3) {
        this.msg(this.fx.gearStuck || (this.hyd && !reserveHydAvailable) ? 'Шасси не выпускается — нет резервного давления' : 'Шасси: недостаточное давление гидравлики');
        this.flapMsgT = this.time;
      }
      return false;
    }
    if (!down && this.fx.noRetract) { if (this.time - this.flapMsgT > 3) { this.msg('Шасси не убирается — неисправность'); this.flapMsgT = this.time; } return false; }
    if (!down && this.altGear) { this.msg('Шасси зафиксировано вручную — убрать нельзя'); return false; }
    if (!down) { if (this.onGround) return false; }
    else if (this.ias > this.p.gearLim) { this.msg('Шасси: слишком быстро (≤ ' + Math.round(this.p.gearLim * 3.6) + ' км/ч)'); return false; }
    if (down && hydState && Math.max(hydState.green, hydState.yellow, hydState.blue * 0.65) < 700.0 && hydState.accumulatorPressure > 700.0) {
      // Emergency accumulator provides a limited reserve for one extension cycle.
      hydState.accumulatorPressure = Math.max(0.0, hydState.accumulatorPressure - 1200.0);
      hydState.accumulatorActive = hydState.accumulatorPressure > 700.0;
      this.msg('Шасси выпускается от аварийного гидроаккумулятора.');
    }
    c.gear = down; return true;
  }

  todDist() {
    const h = Math.max(this.c.apAlt > 3000 ? this.h : 3000, 3000);
    const d1 = (h - 3000) / 9 * (190 + 0.012 * this.elev);
    return d1 + 38000 + 29000 + 14000;
  }

  atTargetIAS() {
    const p = this.p, c = this.c, A = this.A;
    const f = c.flaps;
    const m = this.mass;
    if (c.gear && (f >= 3 || ((this.hyd || this.fx.flapJam) && this.dist < 60000))) return ((this.hyd || this.fx.flapJam) ? 1.3 : 1.24) * stallIAS(m, f, p.S) + 3;
    if (this.emDescent) return Math.min(160, p.flapLim[0] - 8);
    let sched = this.h < 3000 ? 128 : 154;
    const machIAS = p.cruiseM * A.a * Math.sqrt(A.sigma);
    sched = Math.min(sched, machIAS);
    if (this.fx.turb > 0) sched *= 0.92;
    if (this.fx.noRetract) sched = Math.min(sched, this.p.gearLim - 8);
    if (c.gear && this.h < 3000) sched = Math.min(sched, 118);
    let lim = p.flapLim[f] - 8;
    // на заходе скорость такая, чтобы следующая ступень закрылков уже разрешалась
    if (this.dist < 60000 && this.dist > 0) lim = f < 4 ? p.flapLim[f + 1] - 5 : lim;
    const base = Math.max(Math.min(sched, lim), 1.2 * stallIAS(m, f, p.S));
    if (c.spdSel != null && !this.emDescent) {
      const hi = Math.min(p.flapLim[f] - 8, machIAS, c.gear && this.h < 3000 ? 140 : 1e9), lo = 1.2 * stallIAS(m, f, p.S);
      return Math.max(lo, Math.min(c.spdSel, hi));
    }
    return base;
  }

  apVsCmd(dt) {
    const c = this.c, v = this.v;
    let vsCmd;
    if (this.apprCap) {
      const dd = this.D + AIM_OFFSET - this.x;
      const hGS = glideH(dd);
      const dev = this.h - hGS;
      vsCmd = -Math.max(40, v * Math.cos(this.psi) + this.wl.x) * Math.sin(GS_DEG * DEG) - 0.12 * dev;
      if (this.h < FLARE_H && this.c.gear) vsCmd = -(0.4 + 0.25 * this.h);
      vsCmd = clamp(vsCmd, -9, 3);
      this.dev = dev;
    } else {
      const err = c.apAlt - this.h;
      // MCP V/S is selected in feet per minute; convert to the model's metres per second.
      // This changes only the autopilot vertical guidance, not the aerodynamic flight model.
      vsCmd = c.vsHold && !c.appr ? clamp(Number(c.vsSel || 0) / 196.8504, this.emDescent ? -26 : -10, 13) : clamp(0.12 * err, this.emDescent ? -26 : -10, 13);
      if (c.appr && !this.apprCap && this.dist < 40000 && this.dist > 3500 && this.h < 3200 && c.apAlt <= APPR_ALT + 50 && Math.abs(this.yPos) < 500) {
        const gsH = glideH(this.D + AIM_OFFSET - this.x);
        if (this.h > gsH + 40) vsCmd = Math.min(vsCmd, clamp(0.08 * (gsH - 25 - this.h), -8, 0));
      }
      if (vsCmd > 0) {
        const vsCap = (this.Tavail - this.Dr) * v / (this.mass * G);
        vsCmd = Math.min(vsCmd, Math.max(0, 0.85 * vsCap));
        const vmin = 1.18 * stallIAS(this.mass, c.flaps, this.p.S);
        vsCmd = Math.min(vsCmd, Math.max(0, (this.ias - vmin) * 0.6));
        if (this.h + this.elev > this.ceilLim - 200) vsCmd = Math.min(vsCmd, 0);
      } else if (vsCmd < 0) {
        const tIdle = this.Tavail * IDLE;
        const vsIdle = (tIdle - this.Dr) * v / (this.mass * G);
        if (this.emDescent) vsCmd = Math.max(vsCmd, -26 + Math.max(0, this.ias * 1 - 150));
        else if (this.ias > this.atTargetIAS() + 3) vsCmd = Math.max(vsCmd, vsIdle * 0.85);
      }
    }
    // сглаживание
    this.vsCmdS += clamp(vsCmd - this.vsCmdS, -1.6 * dt, 1.6 * dt);
    return this.vsCmdS;
  }

  fpRate(gCmd, extra, rmax) {
    // темп изменения тангажа, чтобы выйти на траекторию gCmd
    const W = this.mass * G;
    const qs = Math.max(this.q * this.p.S, 1) * Math.max(0.6, Math.cos(this.phi));
    const as = this.alphaS;
    const dcl = lerpTab(FLAP_DCL, this.flapAct);
    const aEq = clamp((W * Math.cos(this.gamma) / qs - CL0 - dcl) / CLA, -0.06, as - 0.03);
    const thetaCmd = gCmd + aEq + (extra || 0);
    return clamp(1.2 * (thetaCmd - this.theta), -rmax, rmax);
  }

  // ---------- шаг физики ----------
  step(dt) {
    if (this.done) return;
    const p = this.p, c = this.c;
    this.time += dt; this.simTime += dt;
    this.updateMass();
    this.aero();
    this.updateWind();
    if (this.real) this.framing();
    { const e1 = this.toAp.elev !== undefined ? this.toAp.elev : this.elevA; this.elev = this.elevA + (e1 - this.elevA) * clamp(this.x / Math.max(this.D, 1), 0, 1); }
    const A = this.A, v = this.v, m = this.mass;
    const ias = this.ias;
    const dist = this.dist;
    if (this.onGround && this.taxiOps) this.groundNav(dt);
    if (this.done) return;
    this.evStep(dt);
    if (this.done) return;
    this.atcTick(); this.gateTick(dt); this.comfortTick(dt);
    if (this.airborneOnce && !this.diverted && !this.td && !this.ga && !this.onGround && this.dist < 3200 && this.dist > 300 && this.h < 70 && this.wx && this.wx.level) {
      const mv = this.minVis(), eff = this.wx.visD * (1 + 0.8 * this.gaCount);
      if (eff < mv.need && !this.rwyBlocked) { this.msg('МИНИМУМ! ПОЛОСА НЕ ВИДНА — УХОД НА ВТОРОЙ КРУГ'); this.goAround(); this.atc('min' + this.gaCount, this.cs + ', видимость ' + Math.round(eff) + ' м, ниже минимума. Выполняйте уход, затем решайте: повторный заход или запасной.'); }
    }
    if (this.closedIds.has(this.toAp.id) && !this.diverted && this.dist < 2500 && !this.td && !this.ga && !this.rwyBlocked && this.airborneOnce) { this.rwyBlocked = true; this.msg('ПОЛОСА ЗАКРЫТА! УХОД НА ВТОРОЙ КРУГ!'); }
    if (this.cold) this.startTick(dt);
    this.systemsTick(dt);
    if (this.time - this._rec >= 3) { this._rec = this.time; this.track.push([Math.round(this.x), Math.round(this.yPos || 0), Math.round(this.h), Math.round(this.ias * 3.6), +this.vs.toFixed(1)]); if (this.track.length > 3000) this.track.shift(); }

    // актуаторы
    this.gearPos += clamp((c.gear ? 1 : 0) - this.gearPos, -dt / 7, dt / (this.altGear && this.gearPos < 0.98 ? 22 : 7));
    this.flapAct += clamp(c.flaps - this.flapAct, -dt * 0.35, dt * 0.35);

    // помощник: автоматика конфигурации и снижения
    if (!this.onGround) {
      if (this.assist.auto && !this.autoEngaged && this.h > 200 && (!c.gear || this.fx.noRetract) && ias > 1.18 * stallIAS(m, c.flaps, p.S)) {
        c.apOn = true; c.atOn = true; c.nav = true; c.apAlt = this.recAlt; this.autoEngaged = true;
        this.msg('Автопилот включён');
      }
      if (this.assist.auto && c.apOn && !this.autoDescDone && dist < this.todDist() && c.apAlt > APPR_ALT) {
        c.apAlt = APPR_ALT; this.autoDescDone = true; this.msg('Начинаем снижение');
      }
      if (this.assist.auto && c.apOn && dist < 46000 && !c.appr && !this.vecLeg && (this.autoDescDone || (c.apAlt <= APPR_ALT + 50 && this.h < 3300 && this.diverted))) { c.appr = true; }
      if (this.assist.config && dist < 46000 && dist > 0 && this.h < 3200) {
        this.cfgTimer -= dt;
        if (this.cfgTimer <= 0) {
          this.cfgTimer = 1.2;
          const wantF = dist < 17000 ? 4 : dist < 26000 ? 3 : dist < 34000 ? 2 : dist < 42000 ? 1 : 0;
          if (c.flaps < wantF) this.setFlaps(c.flaps + 1);
          if (!c.gear && dist < 26000) this.setGear(true);
        }
      }
      if (this.assist.config && this.autoEngaged && c.flaps > 0 && dist > 50000 && ias > p.flapLim[c.flaps] * 0.8 + 0 && this.h > 600) {
        // уборка механизации после взлёта по скорости
        this.cfgTimer -= dt;
        if (this.cfgTimer <= 0) { this.cfgTimer = 3; c.flaps = Math.max(0, c.flaps - 1); }
      }
    }

    // захват глиссады
    if (c.appr && c.apOn && !this.apprCap && !this.onGround) {
      const dd = this.D + AIM_OFFSET - this.x;
      // Не теряем возможность захвата на коротком финале: небольшое смещение
      // допускается, но самолёт всё ещё должен быть рядом с осью ВПП и её курсом.
      if (dist < 46000 && dist > 450 && Math.abs(this.h - glideH(dd)) < 55 && this.h < 3200 && Math.abs(this.yPos) < 200 && Math.abs(this.psi) < 15 * DEG) { this.apprCap = true; this.msg('Глиссада захвачена'); }
    }
    if (!c.apOn || !c.appr) { if (this.apprCap && !c.apOn) this.apprCap = false; }
    if (this.apprCap && !this.assist.auto && this.h < 45 && c.apOn) { c.apOn = false; this.apprCap = false; this.msg('Автопилот отключён — выравнивайте вручную!'); }
    if (this.onGround) { this.apprCap = false; }

    // автомат тяги
    if (c.atOn && !this.onGround) {
      let tgt = this.atTargetIAS() / Math.sqrt(A.sigma);
      const vdot = clamp(0.25 * (tgt - v), -1.0, 1.0);
      const Treq = this.Dr + m * G * Math.sin(this.gamma) + m * vdot;
      let thr = this.Tavail > 1 ? ((Treq / this.Tavail) - IDLE) / (1 - IDLE) : 0;
      if (this.h < 12 && this.gearPos > 0.9 && c.flaps >= 3) thr = 0;
      c.thr = clamp(thr, 0, 1);
    }
    // тяга: у каждого двигателя свой рычаг и своя приёмистость
    if (c.atOn && !this.onGround) c.split = false;
    const spoolUp = 0.4, spoolDn = 0.6;
    if (c.rev && (!this.onGround || this.v < 12)) { c.rev = false; if (this.onGround) { c.thr = c.t1 = c.t2 = 0; c.split = false; } }
    const rev = !!c.rev && this.onGround;
    const tg = c.split ? [c.t1, c.t2] : [c.thr, c.thr];
    const Tb = this.fuel > 0 ? p.T0 * Math.pow(A.sigma, 0.85) * (1 - 0.35 * (v / A.a)) * (1 - 0.08 * this.fx.ice) : 0;
    for (let i = 0; i < 2; i++) {
      this.thrA[i] += clamp(tg[i] - this.thrA[i], -spoolDn * dt, spoolUp * dt);
      this.Ti[i] = Tb / 2 * this.eng[i] * (IDLE + (1 - IDLE) * this.thrA[i]);
      if (rev) this.Ti[i] = -Tb / 2 * 0.4 * this.eng[i] * this.thrA[i];
    }
    this.thrAct = (this.thrA[0] + this.thrA[1]) / 2;
    const T = this.Ti[0] + this.Ti[1];
    this.asymT = Tb > 1 ? (this.eng[1] * this.thrA[1] - this.eng[0] * this.thrA[0]) * (rev ? -1 : 1) : 0;
    this.T = T;

    // управление тангажем
    let rate = 0;
    const stick = c.stick;
    if (this.onGround) {
      const auth = clamp((ias - 0.6 * this.vr) / (0.35 * this.vr), 0, 1);
      if (stick > 0.04) rate = stick * 3 * DEG * auth * this.agil;
      else rate = (0 - this.theta) * 1.0; // опускание носа на стойку
      if (this.td && stick <= 0.04) rate = Math.max(-2.5 * DEG, Math.min(rate, 0));
      this.gHold = null;
    } else if (c.apOn) {
      const vsCmd = this.apVsCmd(dt);
      const gCmd = Math.asin(clamp(vsCmd / Math.max(v, 50), -0.3, 0.3));
      const flare = this.apprCap && this.h < FLARE_H;
      rate = this.fpRate(gCmd, (flare ? 0.025 : 0.003) * (vsCmd - this.vs), flare ? 4 * DEG : 3 * DEG);
      this.gHold = null;
    } else if (Math.abs(stick) > 0.04) {
      rate = stick * (stick > 0 ? 3.2 : 2.6) * DEG * this.agil * clamp((ias - 25) / 40, 0, 1);
      this.gHold = null;
    } else if (this.h > 15) {
      if (this.gHold === null) this.gHold = this.gamma;
      rate = this.fpRate(this.gHold, 0, 3 * DEG);
    } else { rate = 0; this.gHold = null; }

    if (!this.onGround) {
      // защита по углу атаки
      if (this.alpha > this.alphaS - 1 * DEG && rate > 0) rate = 0;
      if (this.alpha > this.alphaS) rate = -3 * DEG;
    }
    this.theta += rate * dt;
    this.theta = clamp(this.theta, this.onGround ? 0 : -15 * DEG, 25 * DEG);
    if (this.onGround && this.theta > 14 * DEG) this.theta = 14 * DEG;
    if (this.onGround && this.theta > 11.7 * DEG && !this.stats.tail) {
      this.stats.tail = true; this.incident('tail', 'Касание хвостом', 6, 999);
    }

    // крен и курс
    if (this.vecLeg && !this.onGround) {
      if (this.vecLeg === 1 && this.x < this.D - 45000) this.vecLeg = 2;
      if (this.vecLeg === 2 && (this.x > this.D - 34500 || (Math.abs(this.yPos) < 1800 && Math.abs(this.psi) < 0.5))) this.vecLeg = 0;
      if (!this.vecLeg && this.vecApp) { this.vecApp = false; c.apAlt = APPR_ALT; if (this.apLock <= 0) c.appr = true; }
    }
    if (!this.onGround) {
      const roll = c.roll || 0;
      let phiT = 0;
      if (Math.abs(roll) > 0.04) phiT = roll * 33 * (0.72 + 0.28 * this.agil) * DEG;
      else if (c.apOn && c.nav && this.vecLeg) {
        const T = this.vecT(), psiC = Math.atan2(-(this.yPos - T.y), T.x - this.x) - this.wl.z / Math.max(v, 50);
        phiT = clamp(2.5 * wrapPi(psiC - this.psi), -25 * DEG, 25 * DEG);
      } else if (c.apOn && c.nav) {
        const aim = this.D + AIM_OFFSET - this.x;
        let psiC;
        const ff = -this.wl.z / Math.max(v, 50);
        if (dist > 30000) psiC = Math.atan2(-(this.yPos - this.starTgt(dist)), aim) + ff;
        else { const lim = (20 + 17 * clamp((Math.abs(this.yPos) - 1500) / 2500, 0, 1)) * DEG; psiC = clamp(-this.yPos * (0.0015 + 0.004 * clamp(1 - dist / 8000, 0, 1)), -lim, lim) + ff; }
        phiT = this.hold ? 25 * DEG : clamp(2.5 * wrapPi(psiC - this.psi), -25 * DEG, 25 * DEG);
      } else if (c.apOn && c.hdgM && c.hdgSel != null) {
        const psiT = (c.hdgSel - this.brg) * DEG - this.tf.a;
        phiT = clamp(2.2 * wrapPi(psiT - this.psi), -25 * DEG, 25 * DEG);
      }
      if (Math.abs(roll) <= 0.04) phiT += (this.fx.rollBias + this.dmgRoll) * DEG * clamp(this.h / 100, 0, 1) * (c.apOn ? 0.25 : 1);
      const rr = 5 * (c.apOn ? Math.max(1, this.agil) : this.agil) * DEG * dt;
      this.phi += clamp(phiT - this.phi, -rr, rr);
      this.phi = clamp(this.phi, -35 * DEG, 35 * DEG);
    } else this.phi = 0;

    // топливо
    if (!this.m0) this.m0 = this.mass;
    this.hopt = this.recAlt * (1 + Math.max(0, this.m0 - this.mass) / this.m0);
    const altF = this.h > 5000 ? 1 + clamp(0.06 * ((this.h - this.hopt) / 1000) ** 2, 0, 0.35) : 1;
    const flow = 1.6e-5 * (Math.abs(this.Ti[0]) + Math.abs(this.Ti[1])) * (1 + (0.26 - this.cg) * 0.1) * altF;
    { const tk = this.tk, sum = tk[0] + tk[1] + tk[2];
      if (Math.abs(sum - this.fuel) > 0.5) { if (sum > 0.01) { const s = this.fuel / sum; tk[0] *= s; tk[1] *= s; tk[2] *= s; } else { tk[0] = tk[1] = this.fuel * 0.35; tk[2] = this.fuel * 0.30; } }
      const k = flow / Math.max(1e-9, Math.abs(this.Ti[0]) + Math.abs(this.Ti[1]) || 1e9) * 1; // расход на единицу тяги
      const f0 = 1.6e-5 * Math.abs(this.Ti[0]) * (flow / (1.6e-5 * (Math.abs(this.Ti[0]) + Math.abs(this.Ti[1])) || 1)) * dt, f1 = 1.6e-5 * Math.abs(this.Ti[1]) * (flow / (1.6e-5 * (Math.abs(this.Ti[0]) + Math.abs(this.Ti[1])) || 1)) * dt;
      if (this.xfeed) { const a = tk[0] >= tk[1] ? 0 : 1; tk[a] -= f0 + f1; } else { tk[0] -= f0; tk[1] -= f1; }
      if (this.leak > 0) tk[this.leakSide] -= this.leak * dt;
      for (let i = 0; i < 2; i++) if (tk[i] < 0) { if (this.leak > 0 && i === this.leakSide) this.leak = 0; if (this.xfeed) tk[1 - i] += tk[i]; tk[i] = 0; }
      if (!this.xfeed && this.fuel > 5) for (let i = 0; i < 2; i++) if (tk[i] <= 0.01 && this.eng[i] > 0.01 && !this.cold && this.airborneOnce && (this.Ti[i] || 0) !== 0 && tk[1 - i] > 50) { this.eng[i] = 0; this.msg('ДВИГАТЕЛЬ ' + (i + 1) + ' ОСТАНОВЛЕН: БАК ПУСТ — откройте перекачку'); }
      this.fuel = Math.max(0, tk[0] + tk[1] + tk[2]);
      this.imb = Math.abs(tk[0] - tk[1]);
      if (this.imb > 1500) this.incident('imb', 'Сильный дисбаланс топлива', 4, 999);
    }
    if (this.fuel <= 0 && this.Tavail === 0 && !this.warnings.has('fuel0')) { this.warnings.add('fuel0'); this.msg('Топливо закончилось!'); }
    this.fuelFlowKgH = flow * 3600.0;

    this.asym = this.asymT;
    this.applyFx(dt);
    if (this.onGround) this.stepGround(dt, T);
    else this.stepAir(dt, T);

    // предупреждения
    this.updateWarnings(dt);
    if (!this.done) updateDamage(this, dt);
  }

  // ветер в местной системе координат, видимость и дождь по маршруту
  updateWind() {
    const wx = this.wx, t = this.time, tf = this.tf;
    this.gustF = Math.max(0, Math.sin(t * 0.31) * Math.sin(t * 0.77 + 1));
    const S = wx.spd + wx.gust * this.gustF;
    if (S < 0.05) { this.wl.x = 0; this.wl.z = 0; }
    else { const th = (wx.dir + 180 - this.brg) * DEG, Wx = S * Math.cos(th), Wz = S * Math.sin(th); this.wl.x = Wx * tf.c + Wz * tf.s; this.wl.z = -Wx * tf.s + Wz * tf.c; }
    const u = clamp(this.diverted ? 1 : this.x / Math.max(this.D, 1), 0, 1), k = u < 0.5 ? 0 : (u - 0.5) * 2;
    { const hh = Math.max(0, this.h), wm = 1 + 2 * clamp((hh - 300) / 6000, 0, 1); this.wl.x *= wm; this.wl.z *= 1 + 0.6 * clamp((hh - 300) / 6000, 0, 1); this.wl.z *= this.driftK;
      { const hands = !this.c.apOn && !this.onGround && this.h > 150 && Math.abs(this.c.roll || 0) < 0.04 && this.trackHold; this.thk += ((hands ? 1 : 0) - this.thk) * 0.02; this.wl.z *= 1 - 0.9 * this.thk; } if (wx.jet) this.wl.x += wx.jet * Math.exp(-(((hh - 10500) / 2800) ** 2)); }
    const mixWx = (from, to, fallback) => {
      const a = Number.isFinite(Number(from)) ? Number(from) : fallback;
      const b = Number.isFinite(Number(to)) ? Number(to) : a;
      return a + (b - a) * k;
    };
    this.wxNow.vis = mixWx(wx.vis, wx.visD, 10000);
    this.wxNow.visVisual = mixWx(wx.vis, wx.visFxD == null ? wx.visD : wx.visFxD, 10000);
    // Keep wxNow.rain on its existing simulation path; visual rain can vary
    // independently without changing the aircraft/braking calculations.
    this.wxNow.rain = mixWx(wx.rain, wx.rainD, 0);
    this.wxNow.rainVisual = mixWx(wx.rain, wx.rainFxD == null ? wx.rainD : wx.rainFxD, 0);
    this.wxNow.cloud = mixWx(wx.cloud, wx.cloudD, 0.35);
    this.wxNow.storm = mixWx(wx.storm, wx.stormD, 0);
    this.wxNow.fog = mixWx(wx.fog, wx.fogD, 0);
    this.wxNow.snow = mixWx(wx.snow, wx.snowD, 0);
    this.wxNow.temp = mixWx(wx.temp, wx.tempD, 14);
    this.fogBase = this.h < 4500 ? clamp((8000 - this.wxNow.vis) / 7000, 0, 1) * 0.85 * clamp((4500 - this.h) / 1500, 0, 1) : 0;
  }
  // эффекты ЧП: турбулентность, сдвиг ветра, снос, лопнувшая шина и т.п.
  applyFx(dt) {
    const fx = this.fx, t = this.time;
    if (fx.fog > 0 && !(this.ev && this.ev.id === 'fog')) fx.fog = Math.max(0, fx.fog - dt / 30);
    if (this.wx.gust > 1 && this.h < 1200 && !this.onGround) { const tw = clamp(this.wx.gust / 8, 0, 1) * 0.5 * this.gustF; this.gamma += tw * 0.02 * dt * Math.sin(this.time * 2.7); this.phi += tw * 3 * DEG * dt * Math.sin(this.time * 1.9 + 1); }
    if (fx.smoke > 0 && !(this.ev && this.ev.id === 'cabinFire')) fx.smoke = Math.max(0, fx.smoke - dt / 60);
    if (fx.flash > 0) fx.flash = Math.max(0, fx.flash - dt * 3);
    if (this.onGround) {
      if (fx.tire && !this.airborneOnce && this.v > 3) this.psi += fx.tire * 0.05 * dt * Math.min(1, this.v / 20);
      return;
    }
    if (fx.turb > 0) {
      const n = Math.sin(1.9 * t) * 0.6 + Math.sin(3.3 * t + 1.3) * 0.4, n2 = Math.sin(1.3 * t + 2) * 0.6 + Math.sin(2.9 * t) * 0.4, n3 = Math.sin(2.3 * t + 0.5);
      this.gamma += fx.turb * 0.03 * dt * n;
      this.phi += fx.turb * 4 * DEG * dt * n2;
      this.v = Math.max(5, this.v + fx.turb * 4 * n3 * dt);
      if (!fx.belts) { fx.injT = (fx.injT || 0) + dt * fx.turb; if (fx.injT > 25 && !fx.injDone) { fx.injDone = true; this.incident('belts', 'Пассажиры без ремней получили травмы', 8, 999); } }
    }
    if (fx.ws > 0) { fx.ws -= dt; this.v = Math.max(8, this.v - 1.6 * dt); this.h -= 5 * dt; }
    if (fx.gps) this.yPos += 3.5 * dt * (fx.gpsDir || 1);
  }
  evAction(k) {
    const ev = this.ev; if (!ev || this.done) return;
    const d = EVENT_DEFS[ev.id]; if (d.act) d.act(this, ev, k);
  }
  evBtns() {
    const ev = this.ev; if (!ev || this.done) return [];
    const d = EVENT_DEFS[ev.id]; return d.btns ? d.btns(this, ev) : [];
  }

  stepGround(dt, T) {
    const c = this.c, W = this.mass * G;
    const N = Math.max(0, W - this.L);
    const onRwy = this.onRunway(this.x);
    const paved = !this.taxiOps || this.onPaved();
    // режим руления: малая скорость и газ в нижней трети ползунка — ползунок задаёт скорость руления
    const taxiMode = this.taxiOps && this.v < 24 && c.thr < 0.35;
    if (taxiMode) {
      let vt = c.taxiAuto && !(this.td && !this.td.onDest) ? this.autoV : c.thr / 0.35 * 15;
      if (this.cold) vt = 0;
      if (!paved) vt = Math.min(vt, 6);
      let a = c.brake ? -2.6 : clamp((vt - this.v) * 0.7, -1.8, 1.0);
      if (this.gearPos < 0.9) a = Math.min(a, -1);
      this.v = Math.max(0, this.v + a * dt);
      if (this.v < 0.05 && vt < 0.2) this.v = 0;
    } else {
      let mu = paved ? 0.02 : 0.15;
      if (this.gearPos < 0.9) mu = 0.5;
      if (!c.brake && this.td && c.abrk > 0 && this.v > 3) mu += [0.08, 0.14, 0.22][c.abrk - 1] * (this.fx.slick ? 0.55 : this.wxNow.rain > 0.3 ? 0.8 : 1);
      if (c.brake && this.fx.brakeFail) mu += this.fx.ebrake ? 0.12 : 0.03;
      else if (c.brake) mu += onRwy ? (this.fx.slick ? 0.15 : this.wxNow.rain > 0.3 ? 0.24 : (this.wx && this.wx.snowG) ? 0.2 : 0.30) : 0.2;
      let F = T - this.Dr - mu * N;
      if (this.v < 0.3 && F <= 0) { this.v = 0; }
      else {
        this.v += F / this.mass * dt;
        if (this.v < 0) this.v = 0;
      }
    }
    const manualSteer = c.rudUse ? (c.rud || 0) : (c.roll || 0);
    // На земле даём более плавный отклик рулевого управления; в полёте вход не меняется.
    const steer = this.steerAng = this.taxiOps && c.taxiAuto && !(this.td && !this.td.onDest) ? this.autoSteer : (this.onGround ? manualSteer * 0.5 : manualSteer);
    if (this.taxiOps) {
      if (this.v > 0.8) {
        const sc = Math.abs(steer) > 0.04 ? steer : 0;
        this.psi += sc * Math.min(this.v / 12, 0.7) * (this.v > 30 ? Math.pow(30 / this.v, 2) : 1) * dt;
        if (!sc && onRwy && this.v > 12 && Math.abs(this.psi) < 0.6) this.psi -= this.psi * 0.6 * dt;
      }
    } else if (this.v > 1) {
      if (Math.abs(steer) > 0.04) this.psi += steer * 0.25 * Math.min(1, 25 / Math.max(this.v, 5)) * dt;
      else this.psi -= this.psi * 0.6 * dt;
    }
    if (this.asym && this.v > 3 && !(this.taxiOps && c.taxiAuto)) this.psi -= this.asym * 0.06 * Math.min(1, this.v / 20) * (this.assist.auto ? 0.35 : 1) * dt;
    if (this.fx.gearOne && this.td && this.v > 3) { this.psi += this.fx.gearOne * 0.012 * dt * Math.min(1, this.v / 25); }
    if (this.fx.slick && this.v > 25) this.psi += this.fx.slick * 0.02 * Math.sin(this.time * 0.8) * dt;
    if (this.v > 20 && (this.wl.x || this.wl.z)) this.psi -= this.wl.z * 0.0015 * clamp((this.v - 20) / 20, 0, 1) * (this.assist.auto ? 0.3 : 1) * dt;
    this.psi = wrapPi(this.psi);
    if (this.fx.slide && this.v > 0) this.v = Math.max(0, this.v - this.fx.slide * (2.2 + this.v * 0.035) * dt);
    const prevX = this.x, prevY = this.yPos;
    this.x += (this.v * Math.cos(this.psi) + (this.v > 20 ? this.wl.x * clamp((this.v - 20) / 15, 0, 1) : 0)) * dt;
    this.yPos += this.v * Math.sin(this.psi) * dt;
    this.gamma = 0; this.h = 0;
    if (this.taxiOps) {
      if (!paved && this.v > 8) this.incident('grass', 'Выезд на траву', 3, 30);
      if (paved && !onRwy && this.v > 20) this.incident('taxispeed', 'Превышение скорости руления', 2, 30);
      for (const f of [this.fr0, this.fr1]) {
        const ax = this.x - f.x0;
        const g = this.groundOf(f);
        if (g) {   // настоящие терминалы и ангары
          if (this.v > 1 && groundInWall(g, ax, this.yPos)) { groundHit(this, 'здание'); this.x = prevX; this.yPos = prevY; return; }
          continue;
        }
        if (f.xia) { if (this.yPos > f.term.z && ax > f.term.ax0 && ax < f.term.ax1 && this.yPos < 520 && this.v > 1) { groundHit(this, 'терминал'); this.yPos = f.term.z - 1; return; } continue; }
        if (this.yPos > (f.big ? 348 : 238) && ax > f.len * (f.big ? 0.2 : 0.28) && ax < f.len * (f.big ? 0.7 : 0.65) && this.v > 1) { groundHit(this, 'терминал'); this.yPos = (f.big ? 348 : 238) - 1; return; }
      }
    }
    // отрыв
    if (!this.td && this.v > 25 && this.L >= W && this.theta > 1.5 * DEG && this.gearPos > 0.5 && (!this.taxiOps || onRwy)) {
      this.onGround = false; this.airborneOnce = true; this.gamma = 0.0; this.h = 0.05;
      this.msg('Отрыв! Скорость ' + Math.round(this.ias * 3.6) + ' км/ч');
      return;
    }
    // заход в траву: повреждения копятся, взрыв только если на большой скорости долго нестись по грунту
    if (!onRwy && (this.td || this.v > 30) && !(this.taxiOps && this.onPaved())) { roughGround(this, dt); if (this.done) return; }
    // автотормоз после касания
    if (this.td && this.assist.auto && this.v > 8 && !(this.taxiOps && c.taxiAuto && this.v < 24)) {
      c.brake = true; c.atOn = false; c.split = false;
      const autoRev = this.eng[0] > 0.9 && this.eng[1] > 0.9 && this.v > 32 && this.td.onDest;
      c.rev = autoRev; c.thr = c.t1 = c.t2 = autoRev ? 0.6 : 0;
    }
    // Амортизация стоек после касания: короткое затухающее сжатие/отбой.
    if (this.td) {
      const age = Math.max(0, this.time - this.td.t);
      this.gearBounce = -this.td.bounce * Math.exp(-age * 3.2) * Math.cos(age * 10.5);
    } else this.gearBounce = 0;
    // конец пробега
    if (this.v > this.maxV) this.maxV = this.v;
    // остановились с тяжёлыми повреждениями — сначала эвакуация, потом итоги рейса
    if (this.v < 0.6 && (this.td ? this.time - this.td.t > 2 : this.rough > 0.5) && needEvac(this)) { startEvac(this); return; }
    if (this.td && this.v < 0.6 && this.time - this.td.t > 2) {
      const onDest = this.x >= this.rwy1.s - 20 && this.x <= this.rwy1.e + 20 && Math.abs(this.yPos) <= 35;
      if (this.x > this.rwy1.e && Math.abs(this.yPos) < 50) this.finish('overrun', 'Самолёт остановился за пределами полосы.');
      else if (this.taxiOps && this.td.onDest) { /* продолжаем руление до гейта */ }
      else if (onDest) this.finish('ok', '');
      else if (this.x <= this.rwy0.e + 20) this.finish('forced', 'Вынужденная посадка в аэропорту вылета. Рейс отменён.');
      else this.finish('forced', 'Остановились вне полосы назначения.');
    }
    // прерванный взлёт
    if (!this.td && !this.airborneOnce && this.maxV > 25 && this.v < 0.5) this.finish(this.rough > 0.5 ? 'forced' : 'abort', this.rough > 0.5 ? 'Самолёт выкатился за полосу и повреждён. Эвакуация.' : 'Взлёт прекращён.');
  }

  onRunway(x, y = this.yPos) {
    if (Math.abs(y) > 30) return false; // ВПП 45 м + обочины ±30 м; рулёжки не считаются полосой
    return (x >= this.rwy0.s - 45 && x <= this.rwy0.e + 40) || (x >= this.rwy1.s - 45 && x <= this.rwy1.e + 40);
  }

  stepAir(dt, T) {
    const v = Math.max(this.v, 12), m = this.mass;
    const al = this.alpha, ca = Math.cos(al), sa = Math.sin(al);
    const dv = ((T * ca - this.Dr) / m - G * Math.sin(this.gamma)) * dt;
    const dg = ((this.L * Math.cos(this.phi) + T * sa) / (m * v) - G * Math.cos(this.gamma) / v) * dt;
    if (this.v > 20) this.psi = wrapPi(this.psi + (this.onGround ? 0 : (this.c.rud || 0) * 0.035 * Math.min(1, this.v / 80) * dt) + G * Math.tan(this.phi) / this.v * dt - this.asym * 0.012 * (c0apOn(this) ? 0.1 : this.assist.auto ? 0.4 : 1) * dt);
    this.v = Math.max(5, this.v + dv);
    this.gamma = clamp(this.gamma + dg, -1.2, 1.2);
    this.x += (this.v * Math.cos(this.gamma) * Math.cos(this.psi) + this.wl.x) * dt;
    this.yPos += (this.v * Math.cos(this.gamma) * Math.sin(this.psi) + this.wl.z) * dt;
    this.h += this.v * Math.sin(this.gamma) * dt;
    // перегрузка
    const n = this.L / (m * G);
    this.nz = n;
    if (n > this.stats.maxG) this.stats.maxG = n;
    if (this.ext && this.airborneOnce && this.h > 0.5) {
      toWorld(this.tf, this.x, this.yPos, _tw); const msl = this.h + this.world.ref(_tw.x), e = this.ext;
      const penT = e.t[0] - msl - 4, penB = e.b > 0 ? e.b - msl - 1 : -1;
      if (penB > 0) { if (!airStrike(this, true, penB)) return; }
      else if (penT > 0) { if (!airStrike(this, false, penT)) return; }
    } else if (!this.ext && this.h < 1500 && this.h > 0.5 && this.airborneOnce && terrainAt(this, this.x, this.yPos) > this.h + 3) { this.finish('crash', 'Столкновение с землёй: самолёт врезался в гору.'); return; }
    if (this.h <= 0 && this.gamma <= 0.02) this.touchdown();
    else if (this.h < 0) this.h = 0;
    // пролетели
    if (!this.done && !this.vecLeg && this.x > this.rwy1.e + 20000 && Math.hypot(this.x - this.D, this.yPos) > 40000) this.finish('missed', 'Вы пролетели аэропорт назначения.');
    if (!this.done && this.airborneOnce && !this.vecLeg) {
      const ay = Math.abs(this.yPos);
      for (const [lim, key] of [[15000, 'of1'], [35000, 'of2'], [55000, 'of3']]) if (ay > lim) this.atc(key, this.cs + ', вы ушли от маршрута на ' + Math.round(ay / 1000) + ' км. Возвращайтесь на линию пути' + (lim >= 35000 ? ' немедленно, иначе полёт будет прекращён!' : '.'));
    }
    if (!this.done && this.storyEv && !this.ev) { for (const q of this.storyEv) if (!q.fired && this.time >= q.t) { q.fired = true; this.startEvent(q.id); break; } }
    if (!this.done && this.scamOn && !this.scamDone && !this.ev && this.airborneOnce && !this.onGround && this.h > 1500) { this.scamDone = true; this.startEvent('scamCall'); }
    if (this.fx.icp && this.fx.icp.lv >= 0) { this.fx.icp.lv = this.time - this.icpLeaveT; if (this.fx.icp.lv > 14) this.fx.icp = null; }
    if (!this.done && !this.ev && !this.icpDone && this.airborneOnce && !this.td && !this.diverted && !this.vecLeg && !this.onGround && this.h > 1000 && Math.abs(this.yPos) > 25000) { this.icpDone = true; this.startEvent('intercept'); }
    if (!this.done && Math.abs(this.yPos) > 70000) this.finish('missed', 'Вы слишком далеко ушли от маршрута (' + Math.round(Math.abs(this.yPos) / 1000) + ' км от линии пути).');
  }

  touchdown() {
    const sink = -this.v * Math.sin(this.gamma);
    const tdx = this.x; this.marks.push({ i: this.track.length, text: 'Касание' });
    this.h = 0;
    const lat = Math.abs(this.yPos);
    // допуск = нарисованное покрытие: обочины ±30 м, 60 м до/после полосы (раньше ±24 и строго от порога → взрывы при любой посадке)
    const onDest = tdx >= this.rwy1.s - 40 && tdx <= this.rwy1.e + 40 && lat <= 30;
    const onOrig = tdx >= this.rwy0.s - 40 && tdx <= this.rwy0.e + 40 && lat <= 30;
    const ias = this.ias;
    const belly = this.gearPos < 0.85;
    // конец рейса только при действительно разрушительном ударе; всё остальное — повреждения
    const mlw = this.p.mlw || this.p.mtow * 0.86;
    const hs = sink * (this.mass > mlw ? Math.sqrt(this.mass / mlw) : 1);
    const bank = Math.abs(this.phi) / DEG, crab = Math.abs(this.psi) / DEG, pitch = this.theta / DEG;
    const off = !onDest && !onOrig;
    if (hs > 10.5) { crash(this, 'Слишком жёсткий удар о землю (' + sink.toFixed(1) + ' м/с): самолёт разрушился.'); return; }
    if (bank > 32) { crash(this, 'Крыло зацепило землю: самолёт перевернулся.', ['nose', 'tail', this.phi > 0 ? 'wingR' : 'wingL', 'engL', 'engR', 'gear']); return; }
    if (crab > 40) { crash(this, 'Касание боком: шасси сорвано, самолёт разрушился.', ['gear', 'engL', 'engR', 'wingL', 'tail']); return; }
    if (pitch < -9 && sink > 5) { crash(this, 'Удар носом о полосу.', ['nose', 'gear', 'engL', 'engR']); return; }
    if (this.rwyBlocked && onDest) { crash(this, 'Столкновение с техникой на полосе при посадке.'); return; }
    if (belly && (hs > 7.5 || this.v > 125 || bank > 18)) { crash(this, 'Посадка с невыпущенным шасси: самолёт разрушился.'); return; }
    if (ias * 3.6 > 480) { crash(this, 'Касание на огромной скорости: самолёт разрушился.'); return; }
    const phi0 = this.phi, th0 = this.theta, psi0 = this.psi;
    this.onGround = true; this.gamma = 0;
    this.td = { t: this.time, sink: Math.max(0, sink), v: this.v, ias, pitch: this.theta / DEG, x: tdx, onDest, onOrig, past: tdx - this.rwy1.s, lat, bounce: clamp(sink * 0.018, 0.025, 0.12) };
    this.phi = 0;
    if (lat > 12) this.incident('lat', 'Касание не по оси полосы', 2, 999);
    if (this.theta < 0.3 * DEG) this.incident('nose', 'Касание носовой стойкой', 4, 999);
    if (this.theta > 11.7 * DEG && !this.stats.tail) { this.stats.tail = true; this.incident('tail', 'Касание хвостом', 6, 999); }
    if (sink > 3.4) this.incident('hard', 'Жёсткая посадка', 0, 999);
    touchdownDamage(this, { sink, phi: phi0, theta: th0, lat, v: this.v, psiD: psi0 / DEG });
    touchdownWreck(this, { sink, hs, phi: phi0, theta: th0, psiD: psi0 / DEG });
    if (ias * 3.6 > 400) { this.fx.flapJam = true; smash(this, ['gear'], 0.6); this.msg('Касание на слишком большой скорости — повреждены шасси и закрылки'); }
    if (off) {
      this.incident('offrwy', tdx < this.rwy1.s ? 'Недолёт: касание до полосы' : 'Касание вне полосы', 8, 999);
      this.rough += sink > 3 || this.v > 90 ? 1.2 : 0.3;
    }
    if (belly || hs > 5.5) { gearCollapse(this, belly, sink); this.msg(belly ? 'ПОСАДКА НА БРЮХО! Тормозите, глушите двигатели' : 'ШАССИ СЛОМАНО! Самолёт скользит по полосе'); }
    else this.msg(onOrig && !onDest ? 'Вынужденная посадка на аэродроме вылета' : 'Касание: ' + sink.toFixed(1) + ' м/с');
    // вынужденная посадка в аэропорту вылета — сразу завершить рейс после остановки
  }

  updateWarnings(dt) {
    const w = this.warnings;
    const set = (k, on) => { if (on) w.add(k); else w.delete(k); };
    const A = this.A, ias = this.ias;
    set('stall', this.stallWarn);
    if (this.stalled) { this.stats.stallT += dt; this.incident('stall', 'Сваливание', 5, 25); }
    const over = this.mach > this.p.cruiseM + 0.045 || ias > 175;
    set('over', over);
    if (over) { this.stats.overT += dt; if (this.stats.overT > 3) this.incident('over', 'Превышение скорости', 4, 40); }
    const sinkRate = this.vs;
    set('sink', !this.onGround && this.h < 300 && sinkRate < -9 && this.dist < 30000);
    set('pullup', !this.onGround && this.h < 80 && sinkRate < -11);
    set('gear', !this.onGround && this.h < 250 && this.dist < 8000 && this.dist > 0 && !this.c.gear);
    set('flaps', !this.onGround && this.h < 250 && this.dist < 6000 && this.dist > 0 && this.c.flaps < 3 && this.c.gear && !this.hyd);
    this._tw -= dt;
    if (this._tw <= 0) {
      this._tw = 0.5; let th = false;
      if (!this.onGround && this.airborneOnce && this.h < 1800 && !this.ga) {
        const cp = Math.cos(this.psi), sp = Math.sin(this.psi);
        toWorld(this.tf, this.x, this.yPos, _tw); const rf0 = this.world.ref(_tw.x);
        for (const [ki, k] of [1200, 2600, 4500].entries()) { if (this.ext && !(this.ext.t[ki + 1] - this.ext.t[0] > 25)) continue; if ((this.ext ? this.ext.t[ki + 1] - rf0 : terrainAt(this, this.x + k * cp, this.yPos + k * sp)) > this.h - 120 + (this.vs < -2 ? -this.vs * k / Math.max(this.v, 60) * 0.5 : 0)) { th = true; break; } }
      }
      this._terrWarn = th;
    }
    set('terrain', this._terrWarn);
    set('lowfuel', this.fuel < this.p.burnHr * 0.3 && this.fuel > 0);
    if (w.has('sink') || w.has('pullup')) { this.stats.gpws += dt; this.incident('sink', 'Опасная скорость снижения', 3, 30); }
    if (this.fuel <= 0 && this.Tavail === 0) set('fuel0', true);
    const sys = this.systems, altitude = Math.max(0, this.h + this.elev);
    set('elec', this.airborneOnce && !this.hasElectricalPower());
    const normalElectricalSource = !!(this.elec.engineGen1 || this.elec.engineGen2 || this.elec.apuGen || this.elec.externalPower);
    set('elec_dc', this.airborneOnce && !this.elec.dcBus && !this.elec.ratReady);
    set('elec_ac', this.airborneOnce && !this.elec.acBus && !this.elec.emergencyPower && normalElectricalSource);
    set('battery_low', this.airborneOnce && this.elec.battery && this.elec.batteryCharge <= 0.2 && !normalElectricalSource && !this.elec.ratReady);
    set('rat_low', this.airborneOnce && this.elec.ratDeployed && !this.elec.ratReady);
    set('rat_deployed', this.airborneOnce && this.elec.ratDeployed);
    set('hydreserve', this.airborneOnce && sys.hyd.accumulatorActive);
    set('hydpress', this.airborneOnce && !this.hyd && Math.max(sys.hyd.green, sys.hyd.yellow, sys.hyd.blue, sys.hyd.accumulatorPressure || 0) < 700);
    set('bleed', this.airborneOnce && altitude > 3000 && sys.air.packFlow <= 0);
    set('cabin_alt', this.airborneOnce && sys.air.cabinAlt > 3000);
    set('oxy', this.airborneOnce && sys.air.cabinAlt > 4267 && !sys.air.oxygenOn);
    set('fuelpump', this.eng.some((value, i) => value > 0.5 && (i === 0 ? sys.fuel.pressureL : sys.fuel.pressureR) < 0.5));
  }

  finish(kind, reason) {
    if (this.done) return;
    this.done = true;
    this.result = { kind, reason };
    this.closeEvents(kind);
    this.c.brake = true;
  }

  // ---------- ускорение времени ----------
  allowedWarp() {
    const c = this.c;
    if (this.ev || this.fade > 0 || this.ga || this.rwyBlocked || this.hold || !this.clrTo) return 1;
    if (this.onGround) return this.taxiOps && c.taxiAuto && !this.warnings.size && this.v > 0.5 && !(this.td && !this.td.onDest) ? 4 : 1;
    if (!c.apOn || !c.atOn || this.warnings.size) return 1;
    if (Math.abs(c.roll || 0) > 0.04 || Math.abs(this.phi) > 6 * DEG) return 1;
    if (!c.nav && Math.abs(this.yPos) > 800) return 1;
    const dist = this.dist;
    // заход по глиссаде: если всё делает автоматика, можно слегка ускорить
    if (this.apprCap) {
      if (this.h < 350 || dist < 12000) return 1;   // прямая (после FAF) — всегда ×1
      return 4;
    }
    if (this.h < 250) return 1;
    if (this.h < 700) return dist > 60000 ? 2 : 1;
    // без помощника по механизации игроку нужно время на закрылки — ускорение выключаем раньше
    if (dist < (this.assist.config ? 34000 : 50000)) return dist > 12000 && this.h >= 700 ? 4 : 1;
    let w = (dist - (this.assist.config ? 30000 : 45000)) / (Math.max(this.v, 100) * (this.assist.config ? 20 : 40));
    let r = 1; for (const k of [2, 4, 8, 16, 32, 60, 120]) if (w >= k) r = k;
    return r;
  }
  effectiveWarp() { return Math.min(Math.max(1, this.c.warp), this.allowedWarp()); }

  update(frameDt) {
    const w = this.effectiveWarp();
    this.acc += Math.min(frameDt, 0.05) * 60 * w;
    let n = Math.floor(this.acc); this.acc -= n;
    n = Math.min(n, 140);
    for (let i = 0; i < n && !this.done; i++) this.step(1 / 60);
    return w;
  }

  // ---------- аварийные ситуации ----------
  startEvent(id, o) {
    const d = EVENT_DEFS[id];
    const ev = { id, t0: this.time, okT: 0 };
    this.ev = ev; this.marks.push({ i: this.track.length, text: d.short });
    d.start(this, ev, o);
    return ev;
  }
  resolveEvent(ev, outcome, text) {
    if (!ev || ev.done) return;
    ev.done = true;
    this.evLog.push({ id: ev.id, outcome, title: EVENT_DEFS[ev.id].short });
    if (this.ev === ev) this.ev = null;
    if (text) this.msg(text);
  }
  closeEvents(kind) {
    const ev = this.ev; if (!ev) return;
    let out = kind === 'crash' || kind === 'overrun' ? 'fail' : 'late';
    if (ev.id === 'engRoll' && kind === 'abort') out = 'ok';
    if (this.diverted && kind === 'ok' && ev.id !== 'runway') out = 'ok';
    if (ev.id === 'runway' && this.gaCount === 0 && kind === 'ok') out = 'fail';
    const d = EVENT_DEFS[ev.id]; if (d.close) out = d.close(this, ev, kind, out);
    this.resolveEvent(ev, out, '');
  }
  evStep(dt) {
    if (this.fade > 0) this.fade = Math.max(0, this.fade - dt * 0.5);
    const c = this.c;
    if (this.apLock > 0) { this.apLock -= dt; c.apOn = false; c.appr = false; this.apprCap = false; if (this.apLock <= 0 && this.assist.auto) { c.apOn = true; c.atOn = c.atOn || this.atLock <= 0; } }
    if (this.atLock > 0) { this.atLock -= dt; c.atOn = false; if (this.atLock <= 0 && this.assist.auto) c.atOn = true; }
    if ((this.engCount < 2 || this.fx.noRetract) && c.apOn && c.apAlt > this.ceilLim - 250) c.apAlt = this.ceilLim - 250;
    if (this.ga) this.gaStep(dt);
    if (this.ev) EVENT_DEFS[this.ev.id].tick(this, this.ev, dt);
    else if (!this.done && this.evq) { for (const q of this.evq) if (!q.fired && evWhen(this, q)) { q.fired = true; this.startEvent(q.id, q.o); break; } }
    const a = this.alerts; a.clear();
    if (this.fire && !this.fire.ext) a.add('ПОЖАР ДВИГАТЕЛЯ №' + (this.fire.side + 1));
    if (this.decomp && this.ev && this.ev.id === 'decomp') a.add('РАЗГЕРМЕТИЗАЦИЯ');
    if (this.rwyBlocked && !this.td) a.add('ПОЛОСА ЗАНЯТА — УХОД!');
    if (this.hyd) a.add('ОТКАЗ ГИДРАВЛИКИ');
    if (this.airborneOnce && this.systems.air.cabinAlt > 3000) a.add('ВЫСОТА В КАБИНЕ — КИСЛОРОД');
    if (this.airborneOnce && this.systems.air.packFlow <= 0 && this.h + this.elev > 3000) a.add('НЕТ ПОДАЧИ ВОЗДУХА В САЛОН');
    if (this.systems.air.antiUnavailable) a.add('ПРОТИВООБЛЕДЕНИТЕЛЬ: НЕТ НУЖНОГО ИСТОЧНИКА ПИТАНИЯ ИЛИ ВОЗДУХА');
    if (this.airborneOnce && !this.vecLeg && !this.done && Math.abs(this.yPos) > 15000) a.add('УХОД С МАРШРУТА ' + Math.round(Math.abs(this.yPos) / 1000) + ' КМ');
    if (this.apLock > 0) a.add('ОТКАЗ АВТОПИЛОТА');
    if (this.atLock > 0) a.add('ОТКАЗ АВТОМАТА ТЯГИ');
    if (this.ev) { const al = EVENT_DEFS[this.ev.id].alert; if (al) { const x = al(this, this.ev); if (x) for (const y of [].concat(x)) a.add(y); } }
    if (this.elec.emergencyPower) a.add('АВАРИЙНОЕ ПИТАНИЕ — RAT / ОГРАНИЧЕННАЯ СЕТЬ');
    if (this.elec.ratDeployed && !this.elec.ratReady) a.add('RAT ВЫПУЩЕНА — НЕДОСТАТОЧНЫЙ ВЫХОД');
    if (this.imb > 600 && !this.xfeed) a.add('ДИСБАЛАНС ТОПЛИВА — ПЕРЕКАЧКА');
    if (this.engCount < 2 && !this.cold && !this.evacOn && !(this.fire && !this.fire.ext)) a.add(this.engCount ? 'ДВИГАТЕЛЬ ' + (this.eng[0] < 0.01 ? 1 : 2) + ' — ОТКАЗ' : 'ОБА ДВИГАТЕЛЯ ОТКАЗАЛИ');
  }
  // ---------- запасные аэродромы ----------
  altList() {
    const out = [], p = this.p;
    for (const w of this.world) {
      if (w.id === this.toAp.id && !this.diverted) continue;
      const isClosed = this.closedIds.has(w.id);
      if (this.diverted && w.id === this.divTo) continue;
      const l = toLocal(this.tf, w.wx, w.wz, { x: 0, z: 0 });
      const dx = l.x - this.x, dz = l.z - this.yPos, d = Math.hypot(dx, dz);
      if (d > 520000) continue;
      const rel0 = Math.abs(wrapPi(Math.atan2(dz, dx) - this.psi));
      const need = 8000 + 0.8 * (Math.max(0, this.h - 3000) / 9 * 190 + 81000 * Math.min(1, this.h / 3000)) + (rel0 > 1.4 ? 50000 : rel0 > 0.7 ? 15000 : 0);
      let ok = true, why = '';
      if (isClosed) { ok = false; why = 'закрыт'; }
      else if (w.len < p.minRwy) { ok = false; why = 'полоса коротка'; }
      else if (d < need) { ok = false; why = 'слишком близко/высоко'; }
      else if (this.onGround || this.ga) { ok = false; why = ''; }
      out.push({ w, d, ok, why, lx: l.x, lz: l.z, rel: Math.atan2(dz, dx) - this.psi, label: w.gen ? w.ap.city : w.ap.city + ' (' + w.id + ')' });
    }
    out.sort((a, b) => (b.ok - a.ok) || (a.d - b.d));
    return out;
  }
  altText() { const a = this.altList().find(x => x.ok); return a ? a.label + ' — ' + Math.round(a.d / 1000) + ' км' : 'недоступен'; }
  divertTo(w) {
    const c = this.c;
    if (this.onGround || this.done) return false;
    const p = toWorld(this.tf, this.x, this.yPos, { x: 0, z: 0 });
    const dx = w.wx - p.x, dz = w.wz - p.z, d = Math.hypot(dx, dz), a = Math.atan2(dz, dx);
    const hdgW = this.tf.a + this.psi;
    this.tf = { a, c: Math.cos(a), s: Math.sin(a), ox: p.x, oz: p.z };
    this.psi = wrapPi(hdgW - a); this.x = 0; this.yPos = 0;
    this.D = d; this.toAp = w.ap; this.rwy1 = { s: d, e: d + w.len }; this.fr1 = frameOf(d, w.len, w.id);
    this.rwy0 = { s: -1e7, e: -1e7 + 10 }; this.fr0 = frameOf(-1e7, 10);
    this.elevA = this.elev; this.diverted = true; this.divTo = w.id; this.evq = []; this.rwyBlocked = false;
    {
      // торец полосы: берём тот, к которому проще зайти (самолёт «до» порога), если нет сильного попутного ветра
      const h0 = w.hd != null ? w.hd : Math.round(((((this.wx && this.wx.dir) || 0) % 360) + 360) % 360 / 10) * 10 || 360;
      let hd = h0, best = -1e9, thr = { wx: w.wx, wz: w.wz };
      const a0 = (h0 - this.brg) * DEG;
      for (const hc of [h0, (h0 + 180) % 360]) {
        const ang = (hc - this.brg) * DEG, flip = hc !== h0;
        // порог обратного захода — противоположный конец полосы
        const tx = flip ? w.wx + w.len * Math.cos(a0) : w.wx, tz = flip ? w.wz + w.len * Math.sin(a0) : w.wz;
        const behind = -((p.x - tx) * Math.cos(ang) + (p.z - tz) * Math.sin(ang)); // >0 — самолёт перед порогом
        const wth = ((this.wx && this.wx.dir) + 180 - this.brg) * DEG, head = -((this.wx && this.wx.spd || 0) * Math.cos(wth - ang));
        const score = (behind > 0 ? 100000 : 0) + behind * 0.01 + (head < -3 ? -1e6 : 0);
        if (score > best) { best = score; hd = hc; thr = { wx: tx, wz: tz }; }
      }
      this.arrFrame({ wx: thr.wx, wz: thr.wz, hd }, true); this.arrDone = true;
    }
    c.appr = false; this.apprCap = false; this.autoDescDone = false; this.inXc = undefined; this.gHold = null; this.vsCmdS = 0; this.vecApp = false;
    if (this.ga) this.ga = false;
    if (this.apLock <= 0 && (this.assist.auto || c.apOn)) { c.apOn = true; c.nav = true; }
    this.fade = 0; this.fadeText = 'Курс на запасной аэродром ' + (w.gen ? w.ap.city.replace('Запасной аэродром', 'Запасной') : w.ap.id);
    this.msg('Следуем на ' + (w.gen ? w.ap.city : w.ap.city + ' (' + w.id + ')') + ', ' + Math.round(d / 1000) + ' км');
    return true;
  }
  evHint() {
    if (!this.ev || this.done) return '';
    const st = EVENT_DEFS[this.ev.id].steps(this, this.ev).filter(s => !s.opt && !s.done);
    return st.length ? '⚠ ' + st[0].t : '';
  }
  evView() {
    if (!this.ev) return null;
    const d = EVENT_DEFS[this.ev.id];
    return { title: d.title, steps: d.steps(this, this.ev) };
  }
  extinguish() {
    const fr = this.fire; if (!fr || fr.ext) return;
    fr.ext = true; fr.extAt = this.time; this.eng[fr.side] = 0;
    this.msg('Двигатель №' + (fr.side + 1) + ' остановлен, огнетушитель сработал');
  }
  altGearExt() {
    if (!(this.hyd || this.fx.gearStuck) || this.altGear) return;
    this.altGear = true; this.c.gear = true; this.msg('Запасная выпуска шасси: ~20 секунд');
  }
  emergDescent() {
    if (this.emDescent || !this.decomp) return;
    this.emDescent = true; const c = this.c;
    if (this.apLock <= 0) c.apOn = true;
    c.apAlt = 3000; c.appr = false; c.brake = true; c.atOn = this.atLock <= 0;
    this.msg('Аварийное снижение до 3000 м');
  }
  canGoAround() { return !this.onGround && !this.ga && this.airborneOnce && this.dist < 20000 && this.dist > -300 && this.h < 1500 && !this.td; }
  // настоящие полосы: после взлёта перестраиваем ось на прямую к порогу назначения, за ~75 км — на ось настоящей ВПП назначения
  framing() {
    if (this.diverted || !this.airborneOnce) return;
    if (!this.rebased && this.h > 150 && this.x > this.rwy0.e) this.rebase();
    if (this.rebased && !this.arrDone && !this.onGround) {
      const A = this.world[1], p = toWorld(this.tf, this.x, this.yPos, { x: 0, z: 0 });
      if (Math.hypot(A.wx - p.x, A.wz - p.z) < 75000) this.arrFrame(A, false);
    }
  }
  rebase() {
    const A = this.world[1], p = toWorld(this.tf, this.x, this.yPos, { x: 0, z: 0 });
    const dx = A.wx - p.x, dz = A.wz - p.z, d = Math.hypot(dx, dz), a = Math.atan2(dz, dx), hdgW = this.tf.a + this.psi;
    const c = Math.cos(a), s = Math.sin(a);
    this.tf = { a, c, s, ox: A.wx - this.D * c, oz: A.wz - this.D * s };
    this.x = this.D - d; this.yPos = 0; this.psi = wrapPi(hdgW - a);
    this.rwy0 = { s: -1e7, e: -1e7 + 10 }; this.fr0 = frameOf(-1e7, 10);
    this.rebased = true; this.trf = []; this.hold = null; this.inXc = undefined;
  }
  // A — порог полосы в мировых координатах и её курс hd; ось кадра переносится на ось этой полосы
  arrFrame(A, force) {
    const aN = (A.hd - this.brg) * DEG, c2 = Math.cos(aN), s2 = Math.sin(aN);
    const ox = A.wx - this.D * c2, oz = A.wz - this.D * s2;
    const p = toWorld(this.tf, this.x, this.yPos, { x: 0, z: 0 }), rx = p.x - ox, rz = p.z - oz;
    const x2 = rx * c2 + rz * s2, y2 = -rx * s2 + rz * c2, psi2 = wrapPi(this.tf.a + this.psi - aN);
    const tele = Math.abs(y2) > 22000 || Math.abs(psi2) > 1.3 || x2 > this.D - 18000;
    this.tf = { a: aN, c: c2, s: s2, ox, oz }; this.x = x2; this.yPos = y2; this.psi = psi2;
    this.arrDone = true; this.trf = []; this.hold = null; this.inXc = undefined; this.gHold = null; this.vsCmdS = 0;
    const rw = Math.round((((A.hd % 360) + 360) % 360) / 10) || 36; this.rwyName = rw;
    if (force || tele) { this.vecSet(); this.msg((tele && !force ? 'Радарное векторение: ' : '') + 'Заход на ВПП ' + String(rw).padStart(2, '0') + (this.vecLeg ? ' — разворот на посадочную прямую' : '')); }
  }
  // смена полосы: поворачиваем ось захода вокруг аэропорта и выводим самолёт на новую прямую
  changeRunway() {
    if (this.onGround || this.done) return false;
    // смена полосы = заход с противоположного конца ТОЙ ЖЕ полосы (такая полоса действительно нарисована в мире), порог — её дальний конец
    const c = this.c, tf = this.tf, rl = Math.max(800, (this.rwy1 && this.rwy1.e - this.rwy1.s) || this.toAp.rwy || 2500);
    const B = toWorld(tf, this.D + rl, 0, { x: 0, z: 0 });
    const a2 = tf.a + Math.PI, c2 = Math.cos(a2), s2 = Math.sin(a2);
    this.tf = { a: a2, c: c2, s: s2, ox: B.x - this.D * c2, oz: B.z - this.D * s2 };
    this.ga = false; this.rwyBlocked = false;
    this.x = this.D - 36000; this.yPos = 0; this.psi = 0; this.phi = 0; this.h = clamp(this.h, 1000, 1800); this.gamma = 0; this.gHold = null; this.vsCmdS = 0; this.vecLeg = 0; this.vecApp = false;
    this.fuel = Math.max(0, this.fuel - this.p.burnHr * 0.05);
    const rw = Math.round((((this.brg + this.tf.a / DEG) % 360) + 360) % 360 / 10) || 36;
    this.rwyName = rw; this.fade = 1; this.fadeText = 'Смена полосы: заход на ВПП ' + String(rw).padStart(2, '0');
    c.flaps = this.hyd || this.fx.flapJam ? c.flaps : Math.max(c.flaps, 1); this.flapAct = c.flaps;
    c.apAlt = APPR_ALT; if (this.apLock <= 0) { c.apOn = true; c.appr = true; c.nav = true; } if (this.atLock <= 0) c.atOn = true; this.autoDescDone = true; this.apprCap = false;
    this.msg('Заход на ВПП ' + String(rw).padStart(2, '0'));
    return true;
  }
  goAround() {
    if (!this.canGoAround()) return;
    const c = this.c;
    this.ga = true; this.gaT0 = this.time;
    c.thr = c.t1 = c.t2 = 1; c.split = false; c.atOn = false; c.appr = false; this.apprCap = false; c.brake = false;
    if (this.apLock <= 0) { c.apOn = true; c.nav = true; } else this.gHold = 7 * DEG;
    c.apAlt = 1500;
    if (c.flaps > 2) this.setFlaps(2);
    this.msg('УХОД НА ВТОРОЙ КРУГ!');
  }
  gaStep(dt) {
    const c = this.c;
    c.appr = false; this.apprCap = false; c.brake = false;
    if (this.apLock <= 0 && !c.apOn) c.apOn = true;
    if (this.h > 25 && this.vs > 0 && c.gear && !this.altGear) this.setGear(false);
    if (this.h > 250 && this.atLock <= 0) c.atOn = true; else if (this.h <= 250) { c.thr = c.t1 = c.t2 = 1; c.split = false; c.atOn = false; }
    if (this.apLock > 0 && c.apAlt && this.h > 1000) this.gHold = 0;
    if (this.h > 1350 || this.time - this.gaT0 > 150) this.circuit();
  }
  circuit() {
    const c = this.c;
    this.ga = false; this.gaCount++; this.rwyBlocked = false;
    this.x = this.D - 36000; this.yPos = 0; this.psi = 0; this.phi = 0; this.h = 1500; this.gamma = 0; this.gHold = null; this.vsCmdS = 0; this.vecLeg = 0; this.vecApp = false;
    this.fuel = Math.max(0, this.fuel - this.p.burnHr * 0.06);
    this.fade = 1; this.fadeText = 'Заход по кругу…';
    c.flaps = this.hyd ? c.flaps : 1; this.flapAct = c.flaps;
    c.apAlt = APPR_ALT; if (this.apLock <= 0) { c.apOn = true; c.appr = true; c.nav = true; } c.atOn = this.atLock <= 0; this.autoDescDone = true;
    this.msg('Повторный заход');
  }

  // ---------- подсказки ----------
  hint() {
    const c = this.c, dist = this.dist, kmh = x => Math.round(x * 3.6);
    if (this.done) return '';
    if (this.vecLeg && !this.onGround) return c.apOn && c.nav ? 'Разворот на посадочную прямую — автопилот ведёт к точке захода' : 'Разворот на посадочную прямую: летите на фиолетовую метку на радаре';
    if (!this.onGround && this.airborneOnce && !c.apOn && dist > 15000 && Math.abs(this.yPos) > 700 && this.h > 600 && !this.ev) return 'Ветер снёс вас ' + (this.yPos > 0 ? 'вправо — доверните влево' : 'влево — доверните вправо') + ' к трассе (мини-карта) или включите А/П + НАВ';
    if (this.cold) return this.startReq ? 'Идёт запуск двигателей…' : this.gate.done ? 'Запустите двигатели (кнопка ЗАПУСК у рычагов тяги)' : 'Обслуживание: пассажиры ' + Math.round(this.gate.board * 100) + '%, топливо ' + Math.round(this.gate.fuel * 100) + '%, багаж ' + Math.round(this.gate.bags * 100) + '%';
    const eh = this.evHint(); if (eh) return eh;
    if (this.hold) return 'Ожидание: правый круг, крен ≈25° — осталось ' + Math.max(0, Math.round((2 * Math.PI - 0.35 - this.hold.turned) / DEG)) + '°';
    if (this.onGround && this.taxiOps && !this.clrTo && !this.airborneOnce) return 'Ждите перед полосой — садится борт, затем разрешат взлёт';
    if (this.onGround && this.taxiOps) {
      const g = this.guide, gs = g ? ' — ' + g.label + ', ' + Math.round(g.dist) + ' м' : '';
      if (this.td) {
        if (this.td.onOrig && !this.td.onDest) return '';
        if (this.v > 24 && !c.brake) return 'Нажмите ТОРМОЗ, газ на минимум';
        if (this.v > 24) return 'Торможение…';
        if (c.taxiAuto) return 'Автоматическое руление' + gs;
        if (this.v < 0.5 && c.brake) return 'Отпустите тормоз, газ 15–30% — рулим к гейту' + gs;
        return 'Рулите к гейту' + gs + '. Поворот — штурвал влево/вправо';
      }
      if (!this.airborneOnce && c.thr < 0.35 && !this.lined && this.v < 26) {
        if (c.taxiAuto) return 'Автоматическое руление' + gs;
        if (c.brake && this.v < 1) return 'Отпустите ТОРМОЗ и дайте газ 15–30% — выруливаем' + gs;
        return 'Рулите на полосу' + gs;
      }
    }
    if (this.onGround) {
      if (this.td) {
        if (!c.brake) return 'Нажмите ТОРМОЗ, газ на минимум';
        return this.v > 3 ? 'Торможение…' : '';
      }
      if (c.brake && this.v < 1) return 'Отпустите тормоз (кнопка ТОРМОЗ)';
      if (c.thr < 0.9) return 'Дайте полный газ — тяга вверх';
      if (this.ias < this.vr - 3) return 'Разгон. Скорость отрыва VR: ' + kmh(this.vr) + ' км/ч';
      return 'ТЯНИТЕ РУЧКУ ВВЕРХ — тангаж 10–12°';
    }
    if (this.h < 12 && this.apprCap === false && dist < 3000 && dist > -1500 && c.gear) return 'ВЫРАВНИВАЙТЕ: слегка тяните ручку, газ малый';
    if (this.warnings.has('stall')) return 'Малая скорость! Опустите нос, добавьте тягу';
    if (!this.airborneOnce) return '';
    if (this.apLock > 0 && !this.onGround) {
      // автопилот заблокирован (отказ или ручная миссия): подсказки только для ручного пилотирования
      if (this.warnings.has('stall')) return 'Малая скорость! Опустите нос, добавьте тягу';
      if (dist < 12000 && dist > 3000 && !c.gear) return 'Выпустите шасси';
      if (dist < 16000 && dist > 3000 && c.flaps < 3) return 'Выпустите закрылки (ЗАКР +)';
      return dist > 0 && dist < 30000 ? 'Пилотируйте вручную — целитесь в торец полосы' : '';
    }
    if (!c.apOn && Math.abs(this.yPos) > 400 && dist < 60000 && dist > 0) return 'Вы в стороне от курса — поверните штурвал к оси полосы';
    if (c.apOn && !c.nav && Math.abs(this.yPos) > 500 && dist < 60000 && dist > 0) return 'Нажмите НАВ — автопилот вернёт самолёт на курс';
    const far = dist > this.todDist() + 20000;
    if (c.gear && this.h > 25 && this.vs > 0 && dist > 50000) return 'Уберите шасси (кнопка ШАССИ)';
    if (!c.apOn && this.h > 150 && dist > 50000) return 'Включите автопилот (А/П) и выберите высоту ВЫС ±';
    if (c.flaps > 0 && dist > 50000 && this.h > 500) return 'Уберите закрылки (ЗАКР −)';
    if (far) {
      const w = this.allowedWarp();
      if (w > 1 && c.warp <= 1) return 'Нажмите ×' + w + ' — ускорить время';
      return c.apOn ? 'Набор высоты / крейсерский полёт' : 'Включите автопилот (А/П)';
    }
    if (!this.assist.auto) {
      if (dist > 46000 && c.apAlt > APPR_ALT && dist < this.todDist() + 6000) return 'Пора снижаться: высота автопилота — ' + APPR_ALT + ' м';
    }
    if (dist < 46000 && dist > 3000) {
      if (!c.appr) return 'Нажмите ПОСАДКА — автопилот поймает глиссаду';
      if (!this.apprCap) return c.apAlt > APPR_ALT ? 'Установите высоту ' + APPR_ALT + ' м' : 'Ждём захвата глиссады';
      if (dist < 17000 && c.flaps < 4) return 'Закрылки ПОЛН';
      if (dist < 26000 && !c.gear) return 'Выпустите шасси';
      if (dist < 26000 && c.flaps < 3) return 'Закрылки 3';
      if (dist < 34000 && c.flaps < 2) return 'Закрылки 2';
      if (dist < 42000 && c.flaps < 1) return 'Закрылки 1';
      return 'Снижаемся по глиссаде';
    }
    return '';
  }
}

// ---------- расчёт итогов рейса ----------
export function loadInfo(p, c, fuel, cg) {
  const mass = p.oew + c.pax * PAX_KG + fuel, vs = stallIAS(mass, 2, p.S), k = 1 + (0.25 - cg) * 0.5;
  return { mass, over: mass > p.mtow, v1: Math.round(vs * 1.1 * k * 3.6), vr: Math.round(vs * 1.15 * k * 3.6), v2: Math.round(vs * 1.22 * k * 3.6) };
}
const PART_COST = { nose: 0.03, tail: 0.05, gear: 0.04, engL: 0.08, engR: 0.08, tipL: 0.01, tipR: 0.01, wingL: 0.12, wingR: 0.12 };
export function structCost(p, parts) {
  let k = 0; for (const key in parts) k += (PART_COST[key] || 0) * Math.min(1, parts[key]);
  return Math.round(p.value * Math.min(0.4, k));
}
export function settle(f, contract, career) {
  career = career || {};
  const p = f.p, km = f.distM / 1000;
  const fuelUsed = f.fuel0 - f.fuel;
  const res = f.result || { kind: 'abort', reason: '' };
  const out = { kind: res.kind, reason: res.reason, km, pax: f.pax, fuelUsed, lines: [], quality: '', stars: 0 };
  const fuelCost = Math.round(fuelUsed * FUEL_PRICE * (career.fuelMul || 1));
  const ops = Math.round(km * p.opPerKm);
  const fee = Math.round(1200 * p.mtow / 1000);
  let revenue = 0, repair = 0, mult = 1;
  if (res.kind === 'ok') {
    const s = f.td.sink;
    let q, mq, st;
    if (s <= 0.9) { q = 'Мастерская посадка'; mq = 1.2; st = 5; }
    else if (s <= 1.6) { q = 'Отличная посадка'; mq = 1.1; st = 5; }
    else if (s <= 2.4) { q = 'Хорошая посадка'; mq = 1.0; st = 4; }
    else if (s <= 3.4) { q = 'Жёсткая посадка'; mq = 0.8; st = 3; repair = Math.round(p.value * 0.01); }
    else { q = 'Очень жёсткая посадка'; mq = 0.55; st = 2; repair = Math.round(p.value * 0.04); }
    const pen = Math.min(0.5, f.incidents.reduce((a, i) => a + i.weight, 0) / 100);
    st = Math.max(1, st - Math.floor(pen * 8));
    let bonus = 0;
    if (!f.assist.auto) bonus += 0.25;
    if (!f.assist.config) bonus += 0.10;
    const evOk = f.evLog.filter(e => e.outcome === 'ok').length, evLate = f.evLog.filter(e => e.outcome === 'late').length;
    const evB = Math.min(0.35, evOk * 0.12 + evLate * 0.04);
    out.evBonus = evB;
    const expMin = km / 12.5 + (f.taxiOps ? 30 : 12), tm = f.simTime / 60;
    const sched = tm <= expMin ? 0.06 : tm > expMin * 1.4 ? -0.08 : 0;
    out.comfort = f.comfort; out.paxStars = Math.max(1, Math.min(5, Math.round(1 + f.comfort / 25 - (s > 2.4 ? 1 : 0) + (s < 1 ? 0.5 : 0)))); out.sched = sched; out.tm = tm; out.expMin = expMin;
    const repM = 0.9 + (career.rep == null ? 50 : career.rep) / 500;
    out.repM = repM;
    const evR = f.declared ? 0.05 : 0;
    revenue = Math.round(contract.revenue * mq * (1 - pen * (career.copilot ? 0.75 : 1)) * (1 + bonus + evB + evR + sched) * (0.92 + out.paxStars * 0.03) * repM * (f.diverted ? 0.4 : 1));
    if (career.copilot) out.coFee = Math.round(revenue * 0.06);
    out.diverted = !!f.diverted;
    out.quality = q; out.sink = s; out.stars = st; out.pen = pen; out.bonus = bonus; out.mq = mq;
  } else if (res.kind === 'crash') {
    repair = Math.round(p.value * 0.15);
  } else if (res.kind === 'overrun') {
    revenue = Math.round(contract.revenue * 0.4); repair = Math.round(p.value * 0.02);
  } else if (res.kind === 'forced' || res.kind === 'missed') {
    revenue = 0;
  }
  out.evLog = f.evLog;
  const evOkN = f.evLog.filter(e => e.outcome === 'ok').length, evLateN = f.evLog.filter(e => e.outcome === 'late').length, evFailN = f.evLog.filter(e => e.outcome === 'fail').length;
  out.evOk = evOkN; out.evLate = evLateN; out.evFail = evFailN;
  out.xp = res.kind === 'ok' ? Math.round(20 + out.stars * 12 + 80 * evOkN + 25 * evLateN + (f.declared ? 25 : 0) + Math.min(60, km / 15)) : (res.kind === 'abort' && evOkN ? 60 : 0);
  if (f.dmgScore) repair += Math.round(p.value * 0.012 * f.dmgScore);
  out.dmg = damageList(f);
  // сломанная конструкция не чинится сама: ремонт оплачивается в ангаре
  const cost = structCost(p, f.wreck.parts);
  if (cost > 0) { out.broken = { parts: Object.assign({}, f.wreck.parts), cost: Math.max(cost, repair) }; repair = 0; }
  out.evac = f.evacRes || null;
  out.revenue = revenue; out.fuelCost = fuelCost; out.ops = ops; out.fee = fee; out.repair = repair;
  if (res.kind === 'abort') { out.fuelCost = 0; out.ops = 0; out.fee = 0; out.net = evOkN ? Math.round(contract.revenue * 0.08) : 0; out.evPrem = out.net; }
  else if (res.kind === 'crash') { out.ops = 0; out.fee = 0; out.fuelCost = 0; out.net = -repair; }
  else out.net = revenue - fuelCost - ops - fee - repair - (out.coFee || 0);
  out.crewInc = res.kind === 'ok' && career.crews ? Math.round(revenue * 0.05 * career.crews) : 0; out.net += out.crewInc;
  if (f.evacRes) {
    out.fine = f.evacRes.injured * 40000; out.net -= out.fine;
    if (f.evacRes.clean) out.xp += 60;
  }
  if (f.frostFlew && !f.drill) { out.frostFine = 150000; out.net -= out.frostFine; }
  return out;
}
