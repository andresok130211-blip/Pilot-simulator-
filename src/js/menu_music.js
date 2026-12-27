// Пользовательский локальный плейлист. Аудиофайлы не загружаются на сервер.
import { recordRadioEvent, setRadioContext } from './pilot_radio.js';
let audio = null, tracks = [], index = 0, volume = 0.34, playOrder = [], orderPos = 0, lastStartedTrack = '';
const requestedTitles = ['Last Christmas — Wham!', 'Смешарики — От винта', 'No Roots — Alice Merton', 'Seven Nation Army — The White Stripes', 'Danza Kuduro — Don Omar', 'My Way', 'Cradles — Sub Urban'];
function currentTrackName() { return tracks[index]?.name || ''; }
function report(event) {
  if (!audio || !currentTrackName()) return;
  recordRadioEvent(event, currentTrackName(), audio.currentTime || 0, audio.duration || 0);
}
function getAudio() {
  if (!audio) {
    audio = new Audio(); audio.preload = 'metadata'; audio.loop = false;
    audio.addEventListener('ended', () => {
      report('complete');
      if (tracks.length) advance(1, false);
    });
  }
  return audio;
}
export function requestedMusicTitles() { return requestedTitles.slice(); }
export function loadUserPlaylist(fileList) {
  const selected = Array.from(fileList || []).filter(f => f && ((f.type || '').startsWith('audio/') || /\.(mp3|m4a|aac|ogg|wav|flac)$/i.test(f.name)));
  if (!selected.length) return 0;
  if (audio && !audio.paused) report('skip');
  tracks.forEach(t => URL.revokeObjectURL(t.url));
  tracks = selected.map(file => ({ name: file.name.replace(/\.[^.]+$/, ''), url: URL.createObjectURL(file) }));
  index = 0; playOrder = tracks.map((_, i) => i); orderPos = 0;
  const a = getAudio(); a.pause(); a.src = tracks[0].url; a.volume = volume;
  return tracks.length;
}
export function userPlaylistNames() { return tracks.map(t => t.name); }
export function hasUserPlaylist() { return tracks.length > 0; }
export function setMenuMusicVolume(value) {
  volume = Math.max(0, Math.min(1, Number(value) || 0));
  if (audio && playlistFadeTimer === null) audio.volume = volume;
  if (master && ctx) master.gain.setTargetAtTime(Math.min(.45, volume * .34), ctx.currentTime, .08);
}
export function playUserTrack() {
  if (!tracks.length) return false;
  const a = getAudio(); a.src = tracks[index].url; a.currentTime = 0; a.volume = volume;
  const name = currentTrackName();
  recordRadioEvent(lastStartedTrack === name ? 'replay' : 'start', name, 0, a.duration || 0);
  lastStartedTrack = name;
  a.play().catch(() => {}); return true;
}
export function toggleUserPlaylist() {
  if (!tracks.length) return false;
  const a = getAudio();
  if (a.paused) { a.play().catch(() => {}); return true; }
  a.pause(); return false;
}
export function setUserTrackOrder(order, preserveCurrent = true) {
  const current = index;
  const valid = Array.from(new Set((order || []).map(Number).filter(i => Number.isInteger(i) && i >= 0 && i < tracks.length)));
  playOrder = valid.length ? valid : tracks.map((_, i) => i);
  const found = preserveCurrent ? playOrder.indexOf(current) : -1;
  orderPos = found >= 0 ? found : 0;
  if (playOrder.length) index = playOrder[orderPos];
}
function advance(direction, manual = true) {
  if (!tracks.length) return;
  if (manual && direction > 0) report('skip');
  if (!playOrder.length) playOrder = tracks.map((_, i) => i);
  orderPos = (orderPos + direction + playOrder.length) % playOrder.length;
  index = playOrder[orderPos];
  playUserTrack();
  if (manual && direction < 0) report('back');
}
export function nextUserTrack() { advance(1, true); }
export function previousUserTrack() { advance(-1, true); }
export function currentUserTrack() { return currentTrackName(); }
export function stopUserPlaylist() { if (audio) audio.pause(); }

// Оригинальная синтезированная тема Pilot Simulator — резервный вариант без файлов.
let ctx = null, master = null, timer = null, active = false, step = 0, playlistFadeTimer = null;
function fadePlaylistVolume(target, duration = 360, pauseAtEnd = false) {
  if (!audio) return;
  if (playlistFadeTimer !== null) window.clearInterval(playlistFadeTimer);
  const from = audio.volume, started = performance.now();
  playlistFadeTimer = window.setInterval(() => {
    if (!audio) { window.clearInterval(playlistFadeTimer); playlistFadeTimer = null; return; }
    const p = Math.min(1, (performance.now() - started) / duration);
    const eased = 1 - Math.pow(1 - p, 3);
    audio.volume = Math.max(0, Math.min(1, from + (target - from) * eased));
    if (p >= 1) { window.clearInterval(playlistFadeTimer); playlistFadeTimer = null; if (pauseAtEnd) { audio.pause(); audio.volume = volume; } }
  }, 24);
}
const notes = [261.63,329.63,392,523.25,392,329.63,293.66,349.23,440,587.33,440,349.23,246.94,329.63,392,493.88];
function tone(freq, when, duration, gain) {
  const osc = ctx.createOscillator(), amp = ctx.createGain(), filter = ctx.createBiquadFilter();
  osc.type = 'sine'; osc.frequency.setValueAtTime(freq, when); filter.type = 'lowpass'; filter.frequency.value = 1500;
  amp.gain.setValueAtTime(.0001, when); amp.gain.exponentialRampToValueAtTime(gain, when+.08); amp.gain.exponentialRampToValueAtTime(.0001, when+duration);
  osc.connect(filter); filter.connect(amp); amp.connect(master); osc.start(when); osc.stop(when+duration+.03);
}
function tick() { if (!active || !ctx) return; const t=ctx.currentTime+.03,n=notes[step%notes.length]; tone(n,t,.72,.045); if(step%4===0)tone(n/2,t,1.15,.025); if(step%8===4)tone(n*1.5,t,.48,.012); step++; }
export function startMenuMusic() {
  setRadioContext('menu');
  if (hasUserPlaylist()) { active=false; if(timer!==null){window.clearInterval(timer);timer=null;} if (audio && audio.paused) { audio.volume = 0; playUserTrack(); } fadePlaylistVolume(volume, 420); return; }
  if (active) { if (ctx.state === 'suspended') ctx.resume(); return; }
  try {
    const AudioContext = window.AudioContext || window.webkitAudioContext; if (!AudioContext) return;
    if (!ctx) { ctx = new AudioContext(); master = ctx.createGain(); master.gain.value = Math.min(.45, volume*.34); master.connect(ctx.destination); }
    if (ctx.state === 'suspended') ctx.resume(); master.gain.cancelScheduledValues(ctx.currentTime); master.gain.setTargetAtTime(Math.min(.45, volume*.34), ctx.currentTime, .35); active = true; tick(); timer = window.setInterval(tick,620);
  } catch(e) { active = false; }
}
export function stopMenuMusic() { active=false; if(timer!==null){window.clearInterval(timer);timer=null;} if (master && ctx) { master.gain.cancelScheduledValues(ctx.currentTime); master.gain.setTargetAtTime(0, ctx.currentTime, .12); } if (audio && !audio.paused) fadePlaylistVolume(0, 320, true); }
