// Онлайн-радио Pilot Simulator через Openverse API.
import { recordRadioEvent } from './pilot_radio.js';
// Загружает только короткий список метаданных по запросу; аудио не скачивает и не кэширует.
const API = 'https://api.openverse.org/v1/audio/';
const MOOD_QUERY = {
  mix: 'instrumental music',
  calm: 'ambient piano chill instrumental',
  energy: 'upbeat electronic instrumental',
  night: 'downtempo synth ambient',
  retro: 'retro funk jazz instrumental'
};
const CACHE_TTL = 10 * 60 * 1000;
const MIN_REQUEST_GAP = 5000;
const cache = new Map();
let sourceQueue = [], queue = [], index = -1, volume = 0.34, lastRequestAt = 0, controller = null, lastStartedTrackId = '';
const audio = new Audio();
audio.preload = 'none';
function currentTrack() { return index >= 0 ? queue[index] || null : null; }
function report(event) {
  const track = currentTrack();
  if (track) recordRadioEvent(event, track.title + '|' + track.creator, audio.currentTime || 0, audio.duration || track.duration || 0);
}
audio.addEventListener('ended', () => { report('complete'); nextRemoteRadioTrack(false); });
audio.addEventListener('error', () => {
  if (queue.length > 1) nextRemoteRadioTrack(false);
});
function safeHttps(value) {
  try { const u = new URL(value); return u.protocol === 'https:' ? u.href : ''; } catch (_) { return ''; }
}
function normalize(item) {
  const license = String(item.license || '').toLowerCase();
  const url = safeHttps(item.url);
  const landingUrl = safeHttps(item.foreign_landing_url);
  const filetype = String(item.filetype || '').toLowerCase();
  const duration = Number(item.duration || 0);
  if (!url || !landingUrl || !['cc0', 'pdm'].includes(license)) return null;
  if (!duration || duration < 45) return null;
  if (filetype && !['mp3', 'ogg', 'oga', 'wav', 'mpeg'].includes(filetype)) return null;
  return {
    id: String(item.id || item.identifier || landingUrl),
    title: String(item.title || 'Без названия').replace(/<[^>]*>/g, '').slice(0, 120),
    creator: String(item.creator || 'Автор не указан').slice(0, 100),
    url, landingUrl, license,
    licenseVersion: String(item.license_version || ''),
    licenseUrl: safeHttps(item.license_url) || (license === 'cc0'
      ? 'https://creativecommons.org/publicdomain/zero/1.0/'
      : 'https://creativecommons.org/publicdomain/mark/1.0/'),
    source: String(item.source || item.provider || 'Openverse'),
    attribution: String(item.attribution || ''),
    duration, lang: String(item.language || item.lang || '').toLowerCase(), tags: Array.isArray(item.tags) ? item.tags.slice(0, 12).map(t => String(t.name || t)) : []
  };
}
export async function searchOpenverseRadio({ mood = 'mix', query = '' } = {}) {
  const term = String(query || '').trim().slice(0, 80) || MOOD_QUERY[mood] || MOOD_QUERY.mix;
  const key = term.toLowerCase();
  const cached = cache.get(key);
  if (cached && Date.now() - cached.at < CACHE_TTL) { sourceQueue = cached.tracks.slice(); queue = sourceQueue.slice(); index = -1; return sourceQueue.slice(); }
  if (Date.now() - lastRequestAt < MIN_REQUEST_GAP) {
    throw new Error('Подожди несколько секунд перед следующим поиском.');
  }
  lastRequestAt = Date.now();
  if (controller) controller.abort();
  controller = new AbortController();
  const url = new URL(API);
  url.searchParams.set('q', term);
  url.searchParams.set('license', 'cc0,pdm');
  url.searchParams.set('page_size', '20');
  url.searchParams.set('mature', 'false');
  url.searchParams.set('filter_dead', 'true');
  let response;
  try {
    response = await fetch(url.href, { signal: controller.signal, headers: { Accept: 'application/json' } });
  } catch (error) {
    if (error && error.name === 'AbortError') throw new Error('Поиск отменён.');
    throw new Error('Не удалось подключиться к музыкальному каталогу.');
  }
  if (!response.ok) {
    if (response.status === 429) throw new Error('Каталог временно ограничил запросы. Попробуй немного позже.');
    throw new Error('Музыкальный каталог сейчас недоступен (' + response.status + ').');
  }
  const data = await response.json();
  const found = (Array.isArray(data.results) ? data.results : []).map(normalize).filter(Boolean);
  if (!found.length) throw new Error('Подходящих длинных композиций с CC0 / Public Domain не найдено. Попробуй другой запрос.');
  sourceQueue = found.slice(); queue = sourceQueue.slice();
  index = -1;
  cache.set(key, { at: Date.now(), tracks: found.slice() });
  return sourceQueue.slice();
}
export function setRemoteRadioOrder(order) {
  const currentId = queue[index]?.id;
  const valid = Array.from(new Set((order || []).map(Number).filter(i => Number.isInteger(i) && i >= 0 && i < sourceQueue.length)));
  if (!valid.length) return;
  queue = valid.map(i => sourceQueue[i]);
  const currentPos = currentId ? queue.findIndex(track => track.id === currentId) : -1;
  index = currentPos;
}
export function getRemoteRadioQueue() { return sourceQueue.slice(); }
export function getRemoteRadioTrack() { return currentTrack(); }
export function isRemoteRadioPlaying() { return !audio.paused; }
export function setRemoteRadioVolume(value) { volume = Math.max(0, Math.min(1, Number(value) || 0)); audio.volume = volume; }
async function playAt(nextIndex) {
  if (!queue.length) return false;
  index = (nextIndex + queue.length) % queue.length;
  audio.pause();
  audio.src = queue[index].url;
  audio.volume = volume;
  audio.load();
  try {
    const played = await audio.play();
    const track = queue[index], event = lastStartedTrackId === track.id ? 'replay' : 'start';
    recordRadioEvent(event, track.title + '|' + track.creator, 0, track.duration || 0);
    lastStartedTrackId = track.id;
    return !!played || !audio.paused;
  } catch (_) { return false; }
}
export async function toggleRemoteRadio() {
  if (!queue.length) return false;
  if (!audio.paused) { audio.pause(); return false; }
  if (index < 0) return playAt(0);
  try { await audio.play(); return true; } catch (_) { return false; }
}
export function nextRemoteRadioTrack(manual = true) {
  if (manual) report('skip');
  return playAt(index < 0 ? 0 : index + 1);
}
export async function previousRemoteRadioTrack() {
  const played = await playAt(index <= 0 ? queue.length - 1 : index - 1);
  report('back');
  return played;
}
export function stopRemoteRadio() { audio.pause(); }
