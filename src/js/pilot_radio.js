// Лёгкий локальный алгоритм Pilot Radio. Работает только при действиях игрока.
const STORAGE_KEY = 'pilotsim.radio.feedback.v1';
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
    const data = JSON.parse(localStorage.getItem(STORAGE_KEY) || '{}');
    return data && typeof data === 'object' ? data : {};
  } catch (_) { return {}; }
}
function keyFor(name) { return String(name || '').trim().toLocaleLowerCase().slice(0, 180); }
export function radioMoodLabel(mood) { return MOODS[mood] || MOODS.mix; }
export function rateRadioTrack(name, liked) {
  const key = keyFor(name);
  if (!key) return;
  const data = readFeedback();
  data[key] = { liked: !!liked, at: Date.now() };
  const entries = Object.entries(data).sort((a, b) => (b[1]?.at || 0) - (a[1]?.at || 0)).slice(0, 250);
  try { localStorage.setItem(STORAGE_KEY, JSON.stringify(Object.fromEntries(entries))); } catch (_) {}
}
export function buildRadioQueue(names, mood = 'mix') {
  const feedback = readFeedback();
  const recent = [];
  const scored = (names || []).map((name, index) => {
    const key = keyFor(name), rating = feedback[key];
    const tags = TAGS[mood];
    let score = Math.random() * 0.6;
    if (tags && tags.test(String(name))) score += 5;
    if (rating?.liked === true) score += 8;
    if (rating?.liked === false) score -= 100;
    return { index, score, key };
  });
  scored.sort((a, b) => b.score - a.score);
  const liked = scored.filter(x => feedback[x.key]?.liked === true);
  const neutral = scored.filter(x => !feedback[x.key]);
  const disliked = scored.filter(x => feedback[x.key]?.liked === false);
  const ordered = [...liked, ...neutral, ...disliked];
  // Не даём одной и той же композиции постоянно идти первой.
  if (ordered.length > 2 && ordered[0].key === recent[0]) ordered.push(ordered.shift());
  return ordered.map(x => x.index);
}
