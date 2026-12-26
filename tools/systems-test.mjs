import { PLANES, AP_BY, AIRPORTS, bearing } from '../src/js/data.js';
import { Flight } from '../src/js/sim.js';

function assert(condition, message) {
  if (!condition) throw new Error('SYSTEMS TEST FAILED: ' + message);
}

const plane = PLANES.find(item => item.id === 'ssj') || PLANES[0];
const from = AP_BY.SVO || AIRPORTS[0];
const to = AP_BY.LED || AIRPORTS.find(item => item.id !== from.id);
const options = {
  plane,
  from,
  to,
  bearing: bearing(from, to),
  distM: 500000,
  pax: Math.min(20, plane.seats || 20),
  fuelKg: Math.min(plane.fuelCap, 5000),
  taxi: false,
  cold: true,
  cockpitLevel: 2,
  rnd: () => 0.5,
  wx: { dir: 0, spd: 0, gust: 0, vis: 10000, visD: 10000, rain: 0, rainD: 0, temp: 14, qnh: 1013, cloud: 0.2 }
};

function makeFlight() {
  return new Flight({ ...options });
}

// Electrical buses and battery-only operation.
const f = makeFlight();
f.systemsTick(1);
assert(!f.hasElectricalPower(), 'cold aircraft without a source must have no power');
assert(!f.elec.dcBus && !f.elec.acBus && f.elec.voltage === 0, 'dead buses must show zero voltage');

f.elec.battery = true;
f.elec.avionics = true;
f.systemsTick(1);
assert(f.elec.dcBus, 'battery must energize the DC bus');
assert(!f.elec.acBus, 'battery alone must not energize the AC bus');
assert(f.elec.voltage > 20 && f.elec.voltage < 26, 'battery voltage must reflect a DC-only supply');

// The battery drain must scale with the electrical load.
const light = makeFlight();
const heavy = makeFlight();
for (const item of [light, heavy]) {
  item.elec.battery = true;
  item.elec.avionics = true;
}
heavy.systems.fuel.pumpLF = true;
heavy.systems.fuel.pumpLA = true;
heavy.systems.fuel.pumpRF = true;
heavy.systems.fuel.pumpRA = true;
heavy.systems.fuel.centerL = true;
heavy.systems.fuel.centerR = true;
heavy.systems.hyd.electricPump = true;
heavy.systems.anti.probe = true;
heavy.systems.anti.window = true;
light.systemsTick(120);
heavy.systemsTick(120);
assert(heavy.elec.loadPct > light.elec.loadPct, 'connected electrical consumers must increase network load');
assert(heavy.elec.batteryCharge < light.elec.batteryCharge, 'higher electrical load must drain the battery faster');

// Engine-driven hydraulics, fuel boost pumps and bleed air.
f.eng[0] = 1;
f.systems.hyd.pumpGreen = true;
f.systems.hyd.electricPump = true;
f.systems.fuel.pumpLF = true;
f.systems.air.bleed1 = true;
f.systems.air.pack1 = true;
f.systems.anti.engine1 = true;
f.systems.anti.wing = true;
f.systems.anti.probe = true;
f.systems.anti.window = true;
f.systemsTick(2);
assert(f.systems.hyd.green > 0, 'GREEN pressure must build only with its engine-driven pump');
assert(f.systems.hyd.blue > 0, 'BLUE pressure must build when the electric pump has DC power');
assert(f.systems.fuel.pressureL === 4, 'powered left boost pumps must provide normal fuel pressure');
assert(f.systems.air.bleedPressure > 0 && f.systems.air.packFlow > 0, 'engine bleed must feed a selected air-conditioning pack');
assert(f.systems.air.antiStatus.engine1, 'engine anti-ice must become active with engine bleed');
assert(f.systems.air.antiStatus.wing, 'wing anti-ice must become active with an available bleed source');
assert(f.systems.air.antiStatus.probe, 'probe heat must operate from the DC bus');
assert(!f.systems.air.antiStatus.window, 'window heat must stay inactive without an AC source');
assert(f.systems.air.antiUnavailable, 'selected systems without their required source must be flagged');

// A generator supplies AC and makes window heat available.
f.elec.engineGen1 = true;
f.systemsTick(1);
assert(f.elec.acBus, 'an engine generator must energize the AC bus');
assert(f.systems.air.antiStatus.window, 'window heat must become active with AC power');
assert(!f.systems.air.antiUnavailable, 'all selected anti-ice circuits should be available when their sources exist');

// Pressurization responds to bleed, packs and the automatic pressure controller.
f.onGround = false;
f.h = 4000;
f.systems.air.cabinAlt = 3000;
f.systems.air.pressTarget = 1800;
f.systems.air.landingAlt = 0;
f.systems.air.pressAuto = true;
f.systems.air.outflowOpen = false;
f.systemsTick(1);
assert(f.systems.air.cabinAlt < 3000, 'pressurization must drive cabin altitude toward the selected target');

console.log('PASS: electrical buses/load, battery drain, hydraulics, fuel pumps, bleed air, anti-ice source logic and cabin pressurization.');
