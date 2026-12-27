// Персональные рекомендации Pilot Radio: явные оценки + реальные действия слушателя.
const STORAGE_KEY = 'pilotsim.radio.feedback.v2';
const LEGACY_KEY = 'pilotsim.radio.feedback.v1';
const MOODS = {
  mix: 'Моя волна',
  calm: 'Спокойный полёт',
  energy: 'Энергия',
  night: 'Ночной рейс',
  retro: 'Ретро'
};
const TAGS = {
  calm: /ambient|piano|acoustic|chill|calm|soft|slow|relax|lofi|lounge|классик|спокойн|пиано|акустик/i,
  energy: /rock|metal|dance|edm|electro|pop|punk|upbeat|energetic|drum|энерг|рок|танц|драйв/i,
  night: /ambient|synth|electronic|jazz|dark|chill|night|noir|ноч|синт|джаз/i,
  retro: /70s|80s|90s|retro|disco|funk|classic|oldies|винтаж|ретро|диско/i
};
function readFeedback() {
  try {
    const current = localStorage.getItem(STORAGE_KEY);
    const data = JSON.parse(current || localStorage.getItem(LEGACY_KEY) || '{}');
    return data && typeof data === 'object' ? data : {};
  } catch (_) { return {}; }
}
function keyFor(name) { return String(name || '').trim().toLocaleLowerCase().slice(0, 180); }
function saveFeedback(data) {
  const entries = Object.entries(data).sort((a, b) => (b[1]?.at || 0) - (a[1]?.at || 0)).slice(0, 350);
  try { localStorage.setItem(STORAGE_KEY, JSON.stringify(Object.fromEntries(entries))); } catch (_) {}
}
export function radioMoodLabel(mood) { return MOODS[mood] || MOODS.mix; }

export function rateRadioTrack(name, liked) {
  const key = keyFor(name);
  if (!key) return;
  const data = readFeedback();
  const old = data[key] || {};
  data[key] = { ...old, liked: !!liked, at: Date.now() };
  saveFeedback(data);
}

// Вызывается аудиоплеерами при завершении, пропуске, возврате и запуске трека.
export function recordRadioEvent(event, name, currentTime = 0, duration = 0) {
  const key = keyFor(name);
  if (!key) return;
  const data = readFeedback();
  const old = data[key] || {};
  const ratio = Number.isFinite(+duration) && +duration > 0
    ? Math.max(0, Math.min(1, (+currentTime || 0) / +duration)) : 0;
  let score = Number(old.behaviorScore) || 0;
  let plays = Number(old.plays) || 0;
  let completed = Number(old.completed) || 0;
  let skips = Number(old.skips) || 0;
  let returns = Number(old.returns) || 0;
  if (event === 'start') plays++;
  if (event === 'complete') { score += 5; completed++; }
  if (event === 'skip') {
    skips++;
    if (ratio < 0.12) score -= 4;
    else if (ratio < 0.35) score -= 2;
    else if (ratio >= 0.8) score += 3;
    else if (ratio >= 0.5) score += 1;
  }
  if (event === 'back') { score += 3; returns++; }
  if (event === 'replay') { score += 5; plays++; }
  data[key] = {
    ...old, behaviorScore: Math.max(-30, Math.min(40, score)),
    plays, completed, skips, returns, lastRatio: ratio, at: Date.now()
  };
  saveFeedback(data);
}

export function buildRadioQueue(names, mood = 'mix') {
  const feedback = readFeedback();
  const scored = (names || []).map((item, index) => {
    const name = typeof item === 'string' ? item : String(item?.text || item?.title || '');
    const key = keyFor(typeof item === 'string' ? item : (item?.key || item?.title || name));
    const rating = feedback[key] || {};
    const tags = TAGS[mood];
    let score = Math.random() * 0.35;
    if (tags && tags.test(name)) score += 2.5;
    score += Math.max(-12, Math.min(12, Number(rating.behaviorScore) || 0));
    if (rating.liked === true) score += 7;
    if (rating.liked === false) score -= 14;
    // Новые треки получают шанс, чтобы рекомендации не замыкались на одном наборе.
    if (!rating.at) score += 1.2;
    return { index, score, key, liked: rating.liked };
  });
  scored.sort((a, b) => b.score - a.score);
  return scored.map(x => x.index);
}
