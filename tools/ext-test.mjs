import { fly } from './bot.mjs';
// внешняя земля: ровная (должна долететь) и гора на пути (должен врезаться), и здание
for (const mode of ['flat', 'hill', 'bld']) {
  const { f } = fly('a320', 'SVO', 'LED', { taxi: false, warp: 32, onStep: f => {
    const ref = f.world.ref(0);
    f.ext = { t: [f.elev, f.elev, f.elev, f.elev], b: 0 };
    if (!f.airborneOnce) return;
    const msl = f.h + ref;
    if (mode === 'hill' && f.dist < 400000 && f.dist > 300000) f.ext.t[0] = msl + 50;
    if (mode === 'bld' && f.x > 3000 && f.x < 9000) f.ext.b = msl + 20;
  } });
  console.log(mode, f.result, (f.reason || '').slice(0, 70));
}
