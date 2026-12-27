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

// IAS is derived from true airspeed and air density; tests set the backing
// speed so they never assign to the read-only Flight.ias getter.
function setIAS(flight, targetIAS) {
  flight.v = targetIAS;
  const scale = flight.ias / Math.max(flight.v, 0.001);
  flight.v = targetIAS / Math.max(scale, 0.001);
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

// A320neo uses the original BAT pushbutton to power its displays even on Pro difficulty.
const airbusBattery = makeFlight();
airbusBattery.systemsTick(1);
assert(!airbusBattery.elec.avionics, 'cold A320neo must begin with avionics off');
airbusBattery.toggleAirbusBattery();
airbusBattery.systemsTick(1);
assert(airbusBattery.elec.dcBus && airbusBattery.elec.avionics, 'A320 battery switch must power the display bus');
assert(!airbusBattery.systems.hyd.pumpGreen && !airbusBattery.systems.fuel.pumpLF && !airbusBattery.systems.air.pack1,
  'A320 battery switch must not auto-start other systems on Pro difficulty');
airbusBattery.apu = true;
airbusBattery.elec.apuGen = true;
airbusBattery.systemsTick(1);
airbusBattery.toggleAirbusBattery();
airbusBattery.systemsTick(1);
assert(!airbusBattery.elec.battery && airbusBattery.elec.avionics && airbusBattery.hasElectricalPower(),
  'A320 displays must remain powered by the APU generator when the battery is switched off');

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

// The YELLOW electric pump must build pressure from the DC bus without an engine.
const yellowElectric = makeFlight();
yellowElectric.elec.battery = true;
yellowElectric.elec.avionics = true;
yellowElectric.systems.hyd.yellowElectricPump = true;
yellowElectric.systemsTick(2);
assert(yellowElectric.systems.hyd.yellow > 1000, 'YELLOW electric pump must build pressure from DC power');
const yellowPressure = yellowElectric.systems.hyd.yellow;
yellowElectric.elec.battery = false;
yellowElectric.systemsTick(3);
assert(yellowElectric.systems.hyd.yellow < yellowPressure, 'YELLOW electric-pump pressure must decay after loss of DC power');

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

// Electrical warning coverage: distinguish AC/DC bus faults and low battery reserve.
const acWarning = makeFlight();
acWarning.airborneOnce = true;
acWarning.elec.engineGen1 = false;
acWarning.elec.engineGen2 = false;
acWarning.elec.apuGen = false;
acWarning.elec.externalPower = false;
acWarning.elec.battery = true;
acWarning.elec.batteryCharge = 0.1;
acWarning.systemsTick(0.1);
acWarning.updateWarnings(0);
assert(acWarning.warnings.has('battery_low'), 'low battery reserve without a generator must be announced');
assert(!acWarning.warnings.has('elec_ac'), 'battery-only DC operation must not report a separate AC fault when no normal source is available');

const dcWarning = makeFlight();
dcWarning.airborneOnce = true;
dcWarning.elec.battery = false;
dcWarning.elec.engineGen1 = false;
dcWarning.elec.engineGen2 = false;
dcWarning.elec.apuGen = false;
dcWarning.elec.externalPower = false;
dcWarning.systemsTick(0.1);
dcWarning.updateWarnings(0);
assert(dcWarning.warnings.has('elec_dc'), 'loss of the DC bus without RAT output must be announced');

const acBusWarning = makeFlight();
acBusWarning.airborneOnce = true;
acBusWarning.elec.engineGen1 = true;
acBusWarning.elec.engineGen2 = false;
acBusWarning.elec.apuGen = false;
acBusWarning.elec.externalPower = false;
acBusWarning.elec.battery = true;
acBusWarning.elec.avionics = true;
acBusWarning.systemsTick(0.1);
acBusWarning.elec.acBus = false;
acBusWarning.updateWarnings(0);
assert(acBusWarning.warnings.has('elec_ac'), 'AC bus loss with a normal electrical source must be announced');

// RAT emergency power, automatic deployment and emergency blue hydraulics.
const ratFlight = makeFlight();
ratFlight.onGround = false;
ratFlight.airborneOnce = true;
ratFlight.h = 4500;
setIAS(ratFlight, 70);
ratFlight.elec.battery = false;
ratFlight.elec.engineGen1 = false;
ratFlight.elec.engineGen2 = false;
ratFlight.elec.apuGen = false;
ratFlight.elec.externalPower = false;
ratFlight.elec.avionics = true;
ratFlight.systems.hyd.electricPump = true;
ratFlight.systems.hyd.yellowElectricPump = true;
ratFlight.systemsTick(4.5);
assert(ratFlight.elec.ratDeployed, 'loss of all normal generators in flight must automatically deploy RAT');
assert(ratFlight.elec.ratReady && ratFlight.elec.emergencyPower, 'RAT must supply emergency power after spin-up');
assert(ratFlight.elec.dcBus && ratFlight.elec.essentialBus && !ratFlight.elec.acBus, 'RAT must energize essential DC without pretending the normal AC bus is restored');
assert(ratFlight.elec.loadShed, 'RAT emergency mode must shed non-essential electrical loads');
assert(ratFlight.systems.hyd.blue > 1800 && ratFlight.systems.hyd.ratAvailable, 'RAT must pressurize the emergency BLUE hydraulic circuit');
assert(ratFlight.systems.hyd.yellow === 0, 'non-essential YELLOW electric pump must be shed during RAT operation');
ratFlight.elec.engineGen1 = true;
ratFlight.systemsTick(1);
assert(!ratFlight.elec.emergencyPower && !ratFlight.elec.loadShed, 'normal generator restoration must leave emergency load shedding');
assert(ratFlight.elec.ratDeployed, 'RAT remains deployed until the aircraft is on the ground');

// RAT generator remains unavailable below its operating airspeed, then recovers as airflow increases.
const slowRat = makeFlight();
slowRat.onGround = false;
slowRat.airborneOnce = true;
setIAS(slowRat, 45);
slowRat.elec.battery = false;
slowRat.elec.engineGen1 = false;
slowRat.elec.engineGen2 = false;
slowRat.elec.apuGen = false;
slowRat.systemsTick(4.5);
assert(slowRat.elec.ratDeployed && !slowRat.elec.ratReady, 'RAT must not provide generator output below its operating airspeed');
setIAS(slowRat, 70);
slowRat.systemsTick(0.1);
assert(slowRat.elec.ratReady && slowRat.elec.ratPowerPct === 100, 'RAT emergency generator must recover when airflow becomes sufficient');

// RAT must not auto-deploy on the ground.
const groundPowerLoss = makeFlight();
groundPowerLoss.elec.battery = false;
groundPowerLoss.elec.engineGen1 = false;
groundPowerLoss.elec.engineGen2 = false;
groundPowerLoss.systemsTick(5);
assert(!groundPowerLoss.elec.ratDeployed, 'RAT must not auto-deploy while the aircraft is on the ground');

// Preserve the AVIONICS switch command while the RAT spins up, then restore the essential bus.
const ratRecovery = makeFlight();
ratRecovery.onGround = false;
ratRecovery.airborneOnce = true;
setIAS(ratRecovery, 70);
ratRecovery.elec.battery = false;
ratRecovery.elec.engineGen1 = false;
ratRecovery.elec.engineGen2 = false;
ratRecovery.elec.apuGen = false;
ratRecovery.elec.avionics = true;
ratRecovery.systemsTick(2.0);
assert(ratRecovery.elec.ratDeployed && !ratRecovery.elec.ratReady, 'RAT must remain in spin-up before its emergency generator is ready');
assert(!ratRecovery.hasElectricalPower() && ratRecovery.elec.avionics, 'AVIONICS switch command must be retained while the displays have no power');
ratRecovery.systemsTick(2.0);
assert(ratRecovery.elec.ratReady && ratRecovery.hasElectricalPower(), 'RAT must restore emergency power after its spin-up');
assert(ratRecovery.elec.avionics && ratRecovery.elec.essentialBus, 'essential avionics must recover without cycling the AVIONICS switch');

// A nearly depleted battery may die while RAT is still spinning up; the switch state is retained.
const ratLowBattery = makeFlight();
ratLowBattery.onGround = false;
ratLowBattery.airborneOnce = true;
setIAS(ratLowBattery, 70);
ratLowBattery.elec.battery = true;
ratLowBattery.elec.batteryCharge = 0.0001;
ratLowBattery.elec.engineGen1 = false;
ratLowBattery.elec.engineGen2 = false;
ratLowBattery.elec.apuGen = false;
ratLowBattery.elec.avionics = true;
ratLowBattery.systemsTick(1.0);
assert(!ratLowBattery.elec.battery && ratLowBattery.elec.avionics, 'battery depletion during RAT spin-up must retain the AVIONICS switch selection');
ratLowBattery.systemsTick(3.0);
assert(ratLowBattery.elec.ratReady && ratLowBattery.elec.avionics && ratLowBattery.hasElectricalPower(), 'RAT must restore essential power after battery depletion');

// Hydraulic accumulator reserves pressure for emergency gear and flap actuation.
const reserveGear = makeFlight();
reserveGear.onGround = false;
reserveGear.v = 0;
reserveGear.hyd = true;
reserveGear.c.gear = false;
reserveGear.systems.hyd.accumulatorPressure = 2400;
assert(reserveGear.setGear(true), 'charged hydraulic accumulator must permit emergency gear extension');
assert(reserveGear.systems.hyd.accumulatorPressure < 2400, 'emergency gear extension must consume accumulator reserve');
const reserveFlaps = makeFlight();
reserveFlaps.onGround = false;
reserveFlaps.v = 0;
reserveFlaps.hyd = true;
reserveFlaps.c.flaps = 2;
reserveFlaps.systems.hyd.accumulatorPressure = 2400;
assert(reserveFlaps.setFlaps(3), 'charged hydraulic accumulator must permit emergency flap movement');
assert(reserveFlaps.systems.hyd.accumulatorPressure < 2400, 'emergency flap movement must consume accumulator reserve');

// APU fuel consumption and automatic shutdown on fuel starvation.
const apuFuel = makeFlight();
apuFuel.apu = true;
apuFuel.elec.battery = true;
apuFuel.elec.apuGen = true;
const apuFuelBefore = apuFuel.tk.reduce((sum, value) => sum + value, 0);
apuFuel.systemsTick(360);
const apuFuelAfter = apuFuel.tk.reduce((sum, value) => sum + value, 0);
assert(apuFuel.apuFuelFlowKgH === 115, 'running APU must report its auxiliary fuel flow');
assert(apuFuel.apuFuelUsedKg > 10 && apuFuel.apuFuelUsedKg < 13, 'APU must consume fuel over time');
assert(apuFuelAfter < apuFuelBefore, 'APU fuel use must reduce the available tank quantity');

const starvedApu = makeFlight();
starvedApu.tk = [0.01, 0, 0];
starvedApu.apu = true;
starvedApu.elec.battery = true;
starvedApu.elec.apuGen = true;
starvedApu.systems.air.apuBleed = true;
starvedApu.systemsTick(1);
assert(!starvedApu.apu && !starvedApu.elec.apuGen, 'APU must shut down when all usable fuel is exhausted');
assert(!starvedApu.systems.air.apuBleed, 'APU bleed air must stop when the APU shuts down');

// Engine start must abort when the active engine loses boost-pump pressure.
const failedStart = makeFlight();
failedStart.apu = true;
failedStart.elec.battery = true;
failedStart.elec.avionics = true;
failedStart.elec.apuGen = true;
failedStart.systems.air.apuBleed = true;
failedStart.systems.fuel.pressureL = 4;
failedStart.systems.fuel.pressureR = 0;
failedStart.startReq = true;
failedStart.startTick(5.1);
assert(!failedStart.startReq && failedStart.eng[1] === 0, 'engine 2 start must abort without right-side boost pressure');
assert(failedStart.msgs.some(message => message.text.includes('давления топлива')), 'engine-start abort must explain the missing fuel pressure');

// A supplied aircraft completes the normal two-engine start sequence.
const completeStart = makeFlight();
completeStart.apu = true;
completeStart.elec.battery = true;
completeStart.elec.avionics = true;
completeStart.elec.apuGen = true;
completeStart.systems.air.apuBleed = true;
completeStart.systems.fuel.pressureL = 4;
completeStart.systems.fuel.pressureR = 4;
completeStart.startReq = true;
for (let index = 0; index < 301 && completeStart.startReq; index++) completeStart.startTick(0.1);
assert(!completeStart.startReq && !completeStart.cold, 'valid services must allow the start sequence to complete');
assert(completeStart.eng[0] === 1 && completeStart.eng[1] === 1, 'both engines must reach idle after a successful start');

console.log('PASS: electrical buses/load, APU fuel, starter interlocks, RAT emergency power/airflow, hydraulic accumulator gear/flap reserve, fuel pumps, bleed air, anti-ice and cabin pressurization.');
