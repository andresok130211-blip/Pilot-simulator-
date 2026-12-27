// Пользовательский локальный плейлист. Аудиофайлы не загружаются на сервер.
import { recordRadioEvent, recordRadioAudioFeatures, setRadioContext } from './pilot_radio.js';
let audio = null, tracks = [], index = 0, volume = 0.34, playOrder = [], orderPos = 0, lastStartedTrack = '';
let analysisContext=null,analysisNode=null,analysisSource=null,analysisTimer=null,analysisData=null,previousSpectrum=null,beatEnvelope=[],lastAudioFeatureAt=0;
function stopAudioAnalysis(){
 if(analysisTimer!==null){window.clearInterval(analysisTimer);analysisTimer=null;}
 beatEnvelope=[];previousSpectrum=null;lastAudioFeatureAt=0;
}
function startAudioAnalysis(){
 const a=getAudio();
 try{
  const AudioContext=window.AudioContext||window.webkitAudioContext;
  if(!AudioContext)return;
  if(!analysisContext){
   analysisContext=new AudioContext();
   analysisNode=analysisContext.createAnalyser();analysisNode.fftSize=1024;analysisNode.smoothingTimeConstant=.72;
   analysisSource=analysisContext.createMediaElementSource(a);
   analysisSource.connect(analysisNode);analysisNode.connect(analysisContext.destination);
   analysisData=new Uint8Array(analysisNode.frequencyBinCount);
  }
  if(analysisContext.state==='suspended')analysisContext.resume();
  stopAudioAnalysis();
  analysisTimer=window.setInterval(()=>{
   if(!audio||audio.paused||!currentTrackName()||!analysisNode)return;
   analysisNode.getByteFrequencyData(analysisData);
   const bins=analysisData.length,nyquist=analysisContext.sampleRate/2;
   let low=0,lowN=0,weighted=0,total=0,flux=0;
   for(let i=1;i<bins;i++){
    const hz=i*nyquist/bins,v=analysisData[i]/255;
    if(hz>=45&&hz<=180){low+=v;lowN++;}
    weighted+=hz*v;total+=v;
    if(previousSpectrum)flux+=Math.max(0,v-previousSpectrum[i]);
   }
   previousSpectrum=analysisData.slice();
   const lowEnergy=low/Math.max(1,lowN);
   const onset=Math.min(1,flux/Math.max(1,bins)*5);
   beatEnvelope.push(onset*.72+lowEnergy*.28);if(beatEnvelope.length>96)beatEnvelope.shift();
   const timeData=new Uint8Array(analysisNode.fftSize);analysisNode.getByteTimeDomainData(timeData);
   let sum=0;for(const x of timeData){const v=(x-128)/128;sum+=v*v;}
   const rms=Math.sqrt(sum/timeData.length);
   const centroid=total>0?weighted/total:0;
   const now=Date.now();
   if(now-lastAudioFeatureAt<4000)return;
   lastAudioFeatureAt=now;
   let bestLag=0,best=-1;
   for(let lag=2;lag<=24;lag++){
    if(beatEnvelope.length<lag*3)continue;
    let corr=0,a0=0,b0=0,n=beatEnvelope.length-lag;
    for(let i=0;i<n;i++){const x=beatEnvelope[i],y=beatEnvelope[i+lag];corr+=x*y;a0+=x*x;b0+=y*y;}
    const score=corr/Math.sqrt(Math.max(1e-8,a0*b0));
    if(score>best){best=score;bestLag=lag;}
   }
   let bpm=bestLag?60/(bestLag*.25):0;
   if(bpm>0&&bpm<60)bpm*=2;
   else if(bpm>120)bpm/=2;
   recordRadioAudioFeatures(currentTrackName(),{
    energy:Math.max(0,Math.min(1,rms*2.6)),
    tempo:bpm>=45&&bpm<=180?(bpm-45)/135:undefined,
    brightness:centroid>0?Math.max(0,Math.min(1,(centroid-250)/5000)):undefined,
    bass:lowEnergy
   });
  },250);
 }catch(_){stopAudioAnalysis();}
}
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
      stopAudioAnalysis();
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
  stopAudioAnalysis();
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
  a.play().then(startAudioAnalysis).catch(() => {}); return true;
}
export function toggleUserPlaylist() {
  if (!tracks.length) return false;
  const a = getAudio();
  if (a.paused) { a.play().then(startAudioAnalysis).catch(() => {}); return true; }
  a.pause(); stopAudioAnalysis(); return false;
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
export function stopUserPlaylist() { if (audio) audio.pause(); stopAudioAnalysis(); }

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
