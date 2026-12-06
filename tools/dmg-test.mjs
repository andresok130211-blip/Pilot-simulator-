import { fly } from './bot.mjs';
import { touchdownDamage, updateDamage, initDamage } from '../src/js/damage.js';
let bad = 0;
const ok = (c, s) => { console.log(c ? 'ok  ' : 'FAIL', s); if (!c) bad++; };
// 1) обычные рейсы бота не должны давать повреждений
for (const [pl, a, b] of [['a320', 'SVO', 'LED'], ['ssj', 'SVO', 'KZN'], ['b738', 'LED', 'SVO'], ['b789', 'SVO', 'KRR']]) for (const mode of ['auto', 'manual']) {
  const assist = mode === 'auto' ? { auto: true, config: true } : { auto: false, config: false };
  try {
    const { f } = fly(pl, a, b, { assist, taxi: false, warp: 32, emerg: 0 });
    ok(f.result.kind === 'ok' && f.dmgLog.length === 0, `${pl} ${a}-${b} ${mode}: ${f.result.kind} dmg=${JSON.stringify(f.dmgLog)}`);
  } catch (e) { ok(false, pl + ' ERR ' + e.stack.split('\n').slice(0, 2).join('|')); }
}
// 2) принудительные повреждения
const mk = () => fly('a320', 'SVO', 'LED', { assist: { auto: true, config: true }, taxi: false, warp: 32, stopAtTd: true, emerg: 0 }).f;
let f = mk(); initDamage(f);
touchdownDamage(f, { sink: 4.4, phi: 0, theta: 0.1, lat: 2, v: 70, psiD: 0 });
ok(f.dmg.gear > 0 && (f.dmg.tireL || f.dmg.tireR) && f.fx.tire !== 0, 'жёсткая посадка 4.4 м/с: шасси+шина ' + JSON.stringify(f.dmg));
f = mk(); initDamage(f);
touchdownDamage(f, { sink: 1.0, phi: 8 * Math.PI / 180, theta: 0.1, lat: 2, v: 70, psiD: 0 });
ok(f.dmg.podR > 0 && f.eng[1] < 1, 'касание гондолой при крене: ' + JSON.stringify(f.dmg) + ' eng ' + f.eng);
f = mk(); initDamage(f);
touchdownDamage(f, { sink: 1.0, phi: 0, theta: 0.1, lat: 20, v: 70, psiD: 9 });
ok(f.dmg.tireR > 0, 'боковая нагрузка — шина');
f = mk(); initDamage(f); f.onGround = false; f.h = 3000; f.v = 250; f.done = false;
let t = 0; while (!f.done && t < 80) { f.v = 250; updateDamage(f, 0.1); t += 0.1; }
ok(f.done && f.result.kind === 'crash' && f.dmg.struct > 1, 'перескорость 60+ с: разрушение, t=' + t.toFixed(0));
f = mk(); initDamage(f); f.onGround = false; f.h = 3000; f.nz = 3.3; f.done = false;
t = 0; while (!f.done && t < 30) { f.nz = 3.3; updateDamage(f, 0.1); t += 0.1; }
ok(f.dmg.wing > 0.25 && f.dmgRoll !== 0, 'перегрузка 3.3g: крыло, крен ' + f.dmgRoll.toFixed(1));
f = mk(); initDamage(f); f.onGround = false; f.h = 3000; f.c.flaps = 2; f.v = 80; f.done = false;
t = 0; for (let i = 0; i < 300; i++) { f.v = 120; updateDamage(f, 0.1); } 
ok(f.dmg.flaps > 0 || f.ias < f.p.flapLim[2] + 6, 'закрылки: ias=' + (f.ias).toFixed(0) + ' dmg=' + (f.dmg.flaps || 0).toFixed(2));
console.log(bad ? 'FAILED ' + bad : 'ALL OK');
