// Оригинальная спокойная фоновая тема Pilot Simulator.
// Синтезируется локально через Web Audio: не требует интернета и внешних аудиофайлов.
let ctx = null, master = null, timer = null, active = false, step = 0, volume = 0.34;
const notes = [261.63, 329.63, 392.00, 523.25, 392.00, 329.63, 293.66, 349.23, 440.00, 587.33, 440.00, 349.23, 246.94, 329.63, 392.00, 493.88];
function tone(freq, when, duration, gain) {
  const osc = ctx.createOscillator(), amp = ctx.createGain(), filter = ctx.createBiquadFilter();
  osc.type = 'sine'; osc.frequency.setValueAtTime(freq, when);
  filter.type = 'lowpass'; filter.frequency.value = 1500;
  amp.gain.setValueAtTime(0.0001, when); amp.gain.exponentialRampToValueAtTime(gain, when + 0.08);
  amp.gain.exponentialRampToValueAtTime(0.0001, when + duration);
  osc.connect(filter); filter.connect(amp); amp.connect(master);
  osc.start(when); osc.stop(when + duration + 0.03);
}
function tick() {
  if (!active || !ctx) return;
  const t = ctx.currentTime + 0.03, n = notes[step % notes.length];
  tone(n, t, 0.72, 0.045);
  if (step % 4 === 0) tone(n / 2, t, 1.15, 0.025);
  if (step % 8 === 4) tone(n * 1.5, t, 0.48, 0.012);
  step++;
}
export function setMenuMusicVolume(value) {
  volume = Math.max(0, Math.min(0.45, Number(value) || 0));
  if (ctx && master) master.gain.setTargetAtTime(volume, ctx.currentTime, 0.08);
}
export function startMenuMusic() {
  if (active) { if (ctx && ctx.state === 'suspended') ctx.resume(); return; }
  try {
    const Audio = window.AudioContext || window.webkitAudioContext;
    if (!Audio) return;
    if (!ctx) { ctx = new Audio(); master = ctx.createGain(); master.gain.value = volume; master.connect(ctx.destination); }
    if (ctx.state === 'suspended') ctx.resume();
    active = true; tick(); timer = window.setInterval(tick, 620);
  } catch (e) { active = false; }
}
export function stopMenuMusic() {
  active = false;
  if (timer !== null) { window.clearInterval(timer); timer = null; }
}
