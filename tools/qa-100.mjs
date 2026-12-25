import fs from 'node:fs';
import path from 'node:path';
import { PLANES, AIRPORTS, contractsFor, maxRangeKm, bearing, makeWeather } from '../src/js/data.js';
import { fly } from './bot.mjs';

const LIMIT = Math.max(1, Number.parseInt(process.env.QA_FLIGHTS || '100', 10) || 100);
const BASE_SEED = 0x51A7C0DE;
const OUT_DIR = path.resolve('qa-100');
fs.mkdirSync(OUT_DIR, { recursive: true });

function makeRng(seed) {
  let state = seed >>> 0;
  return () => {
    state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
    return state / 4294967296;
  };
}
function hashText(value) {
  let h = 2166136261;
  for (const ch of String(value)) h = Math.imul(h ^ ch.charCodeAt(0), 16777619) >>> 0;
  return h >>> 0;
}
function shuffle(items, rng) {
  const out = items.slice();
  for (let i = out.length - 1; i > 0; i--) {
    const j = Math.floor(rng() * (i + 1));
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}
function finiteOrNull(value) {
  return Number.isFinite(value) ? Number(value) : null;
}
function csvCell(value) {
  const s = value == null ? '' : String(value);
  return '"' + s.replaceAll('"', '""') + '"';
}
function clean(value, max = 180) {
  return String(value ?? '').replace(/[\r\n|]/g, ' ').trim().slice(0, max);
}

// Use the simulator's actual route eligibility rules (runway length and aircraft range).
const pools = [];
for (const plane of PLANES) {
  const routes = [];
  const seen = new Set();
  for (const from of AIRPORTS) {
    const available = contractsFor(plane, from.id, BASE_SEED ^ hashText(plane.id + from.id));
    for (const route of available) {
      const key = plane.id + '|' + from.id + '|' + route.to;
      if (seen.has(key) || route.km < 250 || route.km > maxRangeKm(plane)) continue;
      seen.add(key);
      routes.push({ plane: plane.id, from: from.id, to: route.to, km: Math.round(route.km) });
    }
  }
  if (routes.length) pools.push(shuffle(routes, makeRng(BASE_SEED ^ hashText(plane.id))));
}
if (!pools.length) throw new Error('No valid plane/route combinations found.');
const selected = [];
let cursor = 0;
while (selected.length < LIMIT) {
  let added = false;
  for (const pool of pools) {
    if (cursor < pool.length) {
      selected.push(pool[cursor]);
      added = true;
      if (selected.length >= LIMIT) break;
    }
  }
  if (!added) break;
  cursor++;
}
if (selected.length < LIMIT) {
  throw new Error('Only ' + selected.length + ' unique eligible flights exist; requested ' + LIMIT + '.');
}

console.log('Pilot Sim 100-flight QA: ' + selected.length + ' unique flights, ' + pools.length + ' aircraft types, ' + AIRPORTS.length + ' airports.');
const rows = [];
for (let i = 0; i < selected.length; i++) {
  const scenario = selected[i];
  const from = AIRPORTS.find(a => a.id === scenario.from);
  const to = AIRPORTS.find(a => a.id === scenario.to);
  const rng = makeRng(BASE_SEED ^ Math.imul(i + 1, 0x45d9f3b));
  const weatherLevel = i % 3;
  const season = [0, 1, 2, 3][Math.floor(i / 3) % 4];
  const tod = i % 3;
  const taxi = i % 5 !== 4;
  const auto = i % 4 !== 3;
  const weather = makeWeather(rng, weatherLevel, bearing(from, to), season);
  let invalidState = '';
  let maxAbsAltitude = 0;
  let maxSpeed = 0;
  let sawAirborne = false;
  let samples = 0;
  const started = Date.now();
  try {
    const result = fly(scenario.plane, scenario.from, scenario.to, {
      wx: weather,
      rnd: rng,
      taxi: taxi,
      tod: tod,
      warp: 32,
      assist: { auto: auto, config: auto },
      onStep(f) {
        samples++;
        if (f.airborneOnce) sawAirborne = true;
        const numbers = [f.x, f.yPos, f.h, f.v, f.ias, f.fuel, f.theta, f.phi];
        if (numbers.some(v => !Number.isFinite(v))) invalidState = invalidState || 'non-finite flight state';
        maxAbsAltitude = Math.max(maxAbsAltitude, Math.abs(Number(f.h) || 0));
        maxSpeed = Math.max(maxSpeed, Number(f.ias) || 0);
      },
    });
    const f = result.f;
    const r = f.result || {};
    const td = f.td || null;
    const warnings = Array.from(f.warnings || []).map(String);
    const incidents = (f.incidents || []).map(item => clean(item.text || item.key || item, 120));
    let status = 'PASS';
    const issues = [];
    if (!f.done) { status = 'FAIL'; issues.push('flight did not finish'); }
    if (r.kind !== 'ok') { status = 'FAIL'; issues.push('result=' + (r.kind || 'missing')); }
    if (!td) { status = 'FAIL'; issues.push('no touchdown record'); }
    else if (td.onDest === false && status !== 'FAIL') { status = 'WARN'; issues.push('alternate / not destination'); }
    if (!sawAirborne) { status = 'FAIL'; issues.push('never became airborne'); }
    if (taxi && !f.parked && status !== 'FAIL') { status = 'WARN'; issues.push('no destination gate parking'); }
    if (invalidState) { status = 'FAIL'; issues.push(invalidState); }

    const sink = td ? finiteOrNull(td.sink) : null;
    const touchdownIas = td ? finiteOrNull(td.ias) : null;
    if (sink != null && sink > 2.4) issues.push('firm/hard touchdown');
    if (sink != null && sink > 3.5 && status !== 'FAIL') status = 'WARN';
    if (warnings.length) issues.push('sim warnings: ' + warnings.length);

    const row = {
      number: i + 1, status: status, plane: scenario.plane,
      from: scenario.from, to: scenario.to, distance_km: scenario.km,
      taxi: taxi, assist: auto ? 'auto' : 'manual',
      weather_level: weatherLevel, season: season, time_of_day: tod,
      wind_mps: Number((weather.spd + (weather.gust || 0)).toFixed(1)),
      visibility_m: Math.round(Math.min(weather.vis || 10000, weather.visD || 10000)),
      result: r.kind || 'missing', finished: !!f.done, airborne: sawAirborne,
      touchdown: !!td, destination_touchdown: td ? td.onDest !== false : false,
      parked_at_gate: !!f.parked,
      touchdown_sink_mps: sink, touchdown_ias_mps: touchdownIas,
      touchdown_lateral_m: td ? finiteOrNull(td.lat) : null,
      touchdown_overrun_m: td ? finiteOrNull(td.past) : null,
      simulated_minutes: Number((result.t / 60).toFixed(1)),
      fuel_remaining_kg: finiteOrNull(f.fuel),
      max_altitude_m: Math.round(maxAbsAltitude),
      max_ias_mps: Number(maxSpeed.toFixed(1)),
      samples: samples,
      elapsed_seconds: Number(((Date.now() - started) / 1000).toFixed(2)),
      warnings: warnings, incidents: incidents,
      reason: clean(r.reason, 240), issues: issues,
    };
    rows.push(row);
    console.log(
      '[' + String(i + 1).padStart(3, '0') + '/' + LIMIT + '] ' +
      status.padEnd(4) + ' ' + scenario.plane.padEnd(5) + ' ' +
      scenario.from + '-' + scenario.to + ' ' +
      String(scenario.km).padStart(5) + 'km ' +
      (auto ? 'AUTO' : 'MAN ') + ' wx=' + weatherLevel + ' ' +
      (taxi ? 'GATE' : 'RWY ') + ' result=' + row.result +
      ' sink=' + (sink == null ? '-' : sink.toFixed(2)) + ' ' + issues.join('; ')
    );
  } catch (error) {
    const row = {
      number: i + 1, status: 'ERROR', plane: scenario.plane,
      from: scenario.from, to: scenario.to, distance_km: scenario.km,
      taxi: taxi, assist: auto ? 'auto' : 'manual',
      weather_level: weatherLevel, season: season, time_of_day: tod,
      result: 'exception', finished: false,
      elapsed_seconds: Number(((Date.now() - started) / 1000).toFixed(2)),
      reason: clean(error && error.stack ? error.stack : error, 500),
      issues: ['exception during simulation'],
    };
    rows.push(row);
    console.error('[' + String(i + 1).padStart(3, '0') + '/' + LIMIT + '] ERROR ' +
      scenario.plane + ' ' + scenario.from + '-' + scenario.to + ': ' + clean(error && error.message ? error.message : error));
  }
}

const counts = {
  requested: LIMIT,
  executed: rows.length,
  passed: rows.filter(x => x.status === 'PASS').length,
  warnings: rows.filter(x => x.status === 'WARN').length,
  failed: rows.filter(x => x.status === 'FAIL' || x.status === 'ERROR').length,
  aircraft_types: [...new Set(rows.map(x => x.plane))].length,
  distinct_routes: [...new Set(rows.map(x => x.from + '-' + x.to))].length,
  weather_levels: [...new Set(rows.map(x => x.weather_level))].sort(),
  taxi_gate_runs: rows.filter(x => x.taxi).length,
  runway_start_runs: rows.filter(x => !x.taxi).length,
  autopilot_runs: rows.filter(x => x.assist === 'auto').length,
  manual_runs: rows.filter(x => x.assist === 'manual').length,
};
const report = {
  title: 'Pilot Simulator — 100-flight automated QA',
  generated_at: new Date().toISOString(),
  scope: 'Deterministic Node.js simulation using the same Flight model and scripted pilot in tools/bot.mjs. This is not a 100-session rendered Godot/Android playtest.',
  counts: counts,
  aircraft: [...new Set(rows.map(x => x.plane))].sort(),
  flights: rows,
};
fs.writeFileSync(path.join(OUT_DIR, 'report.json'), JSON.stringify(report, null, 2) + '\n');
const headers = Object.keys(rows[0] || {});
const csv = [headers.map(csvCell).join(','), ...rows.map(row =>
  headers.map(key => csvCell(Array.isArray(row[key]) ? row[key].join('; ') : row[key])).join(',')
)].join('\n');
fs.writeFileSync(path.join(OUT_DIR, 'report.csv'), csv + '\n');
const mdRows = rows.map(x =>
  '| ' + x.number + ' | ' + x.plane + ' | ' + x.from + '–' + x.to + ' | ' +
  x.distance_km + ' | ' + x.weather_level + ' | ' + x.assist + ' | ' +
  (x.taxi ? 'гейт–гейт' : 'с ВПП') + ' | ' + x.result + ' | ' +
  (x.touchdown_sink_mps == null ? '—' : x.touchdown_sink_mps.toFixed(2)) + ' | ' +
  x.status + ' | ' + clean([...(x.issues || []), x.reason].filter(Boolean).join('; '), 120) + ' |'
);
const md = [
  '# Pilot Simulator — автоматический прогон 100 полётов',
  '',
  'Дата: ' + report.generated_at,
  '',
  '> Это 100 прогонов модели полёта и автоматического/ручного пилота в Node.js. Они не заменяют визуальную проверку 3D-сцен в Godot и проверку на реальном Android-устройстве.',
  '',
  '## Сводка',
  '',
  '- Выполнено: **' + counts.executed + '/' + counts.requested + '**',
  '- Успешно: **' + counts.passed + '**',
  '- С предупреждениями: **' + counts.warnings + '**',
  '- Ошибки/срывы: **' + counts.failed + '**',
  '- Типов самолётов: **' + counts.aircraft_types + '**',
  '- Уникальных маршрутов: **' + counts.distinct_routes + '**',
  '- Погода: уровни ' + counts.weather_levels.join(', '),
  '- Полный цикл через стоянки: ' + counts.taxi_gate_runs + '; старт с ВПП: ' + counts.runway_start_runs,
  '- С автопилотом: ' + counts.autopilot_runs + '; ручные сценарии: ' + counts.manual_runs,
  '',
  '## Все сценарии',
  '',
  '| № | Самолёт | Маршрут | км | Погода | Управление | Руление | Результат | Касание, м/с | Статус | Примечание |',
  '|--:|:--|:--|--:|--:|:--|:--|:--|--:|:--|:--|',
  ...mdRows,
  '',
  '## Примечания',
  '',
  '- PASS: штатное завершение рейса с результатом ok, взлётом и записью касания.',
  '- WARN: нестандартное, но не обязательно аварийное поведение (например, запасной аэродром или отсутствие отметки парковки).',
  '- FAIL/ERROR: незавершённый рейс, результат не ok, отсутствие взлёта/касания, некорректное числовое состояние или исключение.',
  '- Касание свыше 2,4 м/с записывается как примечание, а не автоматический провал.',
].join('\n');
fs.writeFileSync(path.join(OUT_DIR, 'report.md'), md + '\n');
console.log('\nSUMMARY ' + JSON.stringify(counts));
console.log('Reports written to ' + OUT_DIR);
if (counts.executed !== LIMIT || counts.failed > 0) process.exitCode = 1;
