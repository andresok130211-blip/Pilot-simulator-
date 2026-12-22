import { fly } from './bot.mjs';
for (const mode of ['belly', 'hard']) {
  const { f } = fly('a320', 'SVO', 'LED', { taxi: false, warp: 32, onStep: f => {
    if (mode === 'belly' && f.airborneOnce && f.dist < 9000 && !f.td) { f.c.gear = false; f.gearPos = Math.min(f.gearPos, 0.1); }
    if (mode === 'hard' && !f.td && f.h < 12 && f.h > 0.5 && f.dist < 4000 && f.vs > -7) { f.gamma = -0.1; }
  } });
  console.log(mode, f.result, f.collapsed ? 'collapsed' : '', f.td && f.td.sink.toFixed(1), f.dmgLog.join(','), (f.reason || '').slice(0, 70));
}
