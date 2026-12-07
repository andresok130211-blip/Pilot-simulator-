import { fly } from './bot.mjs';
for (const [pl, a, b, dv] of [['a320', 'SVO', 'LED', 0.5], ['a320', 'SVO', 'LED', 0.85], ['b77w', 'SVO', 'LED', 0.7], ['a333', 'SVO', 'LED', 0.9]]) {
  let tp = 0, maxY = 0;
  const { f } = fly(pl, a, b, { taxi: false, warp: 32, divert: dv, onStep: f => { if (f.diverted) { maxY = Math.max(maxY, Math.abs(f.yPos)); } } });
  console.log(pl, dv, f.result.kind, f.diverted, 'leg', f.vecLeg, 'td', f.td && f.td.sink.toFixed(1), 'x-D', Math.round(f.x - f.D), 'maxY', Math.round(maxY), (f.result.reason || '').slice(0, 60));
}
