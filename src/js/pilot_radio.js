// Локальный движок Pilot Radio: долгий вкус, настроение сессии и контекстные профили.
const STORAGE_KEY='pilotsim.radio.engine.v3', LEGACY_KEY='pilotsim.radio.feedback.v2';
const DIMENSIONS=['energy','valence','tempo','vocal','familiarity','brightness','bass'];
const MOODS={mix:'Моя волна',calm:'Спокойный полёт',energy:'Энергия',night:'Ночной рейс',retro:'Ретро'};
const TAGS={
 calm:/ambient|piano|acoustic|chill|calm|soft|slow|relax|lofi|lounge|классик|спокойн|пиано|акустик/i,
 energy:/rock|metal|dance|edm|electro|pop|punk|upbeat|energetic|drum|энерг|рок|танц|драйв/i,
 night:/ambient|synth|electronic|jazz|dark|chill|night|noir|ноч|синт|джаз/i,
 retro:/70s|80s|90s|retro|disco|funk|classic|oldies|винтаж|ретро|диско/i
};
const TAG_PATTERNS={
 energyHigh:/rock|metal|dance|edm|electro|punk|drum|upbeat|energetic|драйв|танц|рок/i,
 energyLow:/ambient|sleep|piano|calm|soft|relax|акустик|спокойн|эмбиент/i,
 valenceHigh:/happy|bright|positive|joy|summer|uplifting|весел|радост|позитив|летн/i,
 valenceLow:/sad|dark|melancholy|blue|lonely|груст|мрач|печал/i,
 vocalHigh:/vocal|voice|singer|lyrics|song|вокал|песн|голос/i,
 vocalLow:/instrumental|no vocals|без вокал|инструментал/i
};
const clamp=n=>Math.max(0,Math.min(1,Number(n)||0));
const baseVector=()=>({energy:.5,valence:.5,tempo:.5,vocal:.5,familiarity:.25,brightness:.5,bass:.5});
const keyFor=s=>String(s||'').trim().toLocaleLowerCase().slice(0,180);
function blankState(){
 const user=baseVector();
 return {user_vec:user,session_vec:{...user},context_vecs:{},session_context_vecs:{},tracks:{},bans:[],history:[],cooldowns:{},transitions:{},pendingTransition:null,activeContext:'flight',filters:{lang:'any',novelty:'balanced'},ratings:{}};
}
function loadState(){
 try{
  const raw=JSON.parse(localStorage.getItem(STORAGE_KEY)||'null');
  if(raw&&raw.user_vec&&raw.session_vec){const contexts=Object.fromEntries(Object.entries(raw.context_vecs||{}).map(([k,v])=>[k,{...baseVector(),...v}]));return {...blankState(),...raw,user_vec:{...baseVector(),...raw.user_vec},session_vec:{...baseVector(),...raw.session_vec},tracks:raw.tracks||{},context_vecs:contexts,session_context_vecs:Object.fromEntries(Object.entries(raw.session_context_vecs||{}).map(([k,v])=>[k,{...baseVector(),...v}])),history:raw.history||[],bans:raw.bans||[],ratings:raw.ratings||{},transitions:raw.transitions||{},pendingTransition:raw.pendingTransition||null};}
 }catch(_){}
 const old=blankState();
 try{
  const legacy=JSON.parse(localStorage.getItem(LEGACY_KEY)||'{}');
  for(const [key,v] of Object.entries(legacy||{})){old.ratings[key]=v;if(v?.liked===false)old.bans.push(key);}
 }catch(_){}
 return old;
}
let state=loadState(),catalog=new Map();
// Переносим профили прежнего автоматического деления по времени
// в новые явные контексты, не затирая уже накопленные оценки.
if(!state.context_vecs.flight&&state.context_vecs['flight-day'])state.context_vecs.flight={...baseVector(),...state.context_vecs['flight-day']};
if(!state.context_vecs.night&&state.context_vecs['flight-night'])state.context_vecs.night={...baseVector(),...state.context_vecs['flight-night']};
if(!state.session_context_vecs.flight&&state.session_context_vecs['flight-day'])state.session_context_vecs.flight={...baseVector(),...state.session_context_vecs['flight-day']};
if(!state.session_context_vecs.night&&state.session_context_vecs['flight-night'])state.session_context_vecs.night={...baseVector(),...state.session_context_vecs['flight-night']};
function saveState(){
 state.history=state.history.slice(-60);state.bans=[...new Set(state.bans)].slice(-500);
 state.transitions=Object.fromEntries(Object.entries(state.transitions||{}).sort((a,b)=>(b[1].at||0)-(a[1].at||0)).slice(0,800));
 state.tracks=Object.fromEntries(Object.entries(state.tracks).sort((a,b)=>(b[1].at||0)-(a[1].at||0)).slice(0,500));
 try{localStorage.setItem(STORAGE_KEY,JSON.stringify(state));}catch(_){}
}
function vectorFor(item){
 if(item?.vector){const v={};for(const d of DIMENSIONS)v[d]=clamp(item.vector[d]??.5);return v;}
 const text=[item?.title,item?.artist,item?.creator,item?.text,...(item?.tags||[])].filter(Boolean).join(' ').toLowerCase();
 const v=baseVector();
 if(TAG_PATTERNS.energyHigh.test(text))v.energy=.82;
 if(TAG_PATTERNS.energyLow.test(text))v.energy=.22;
 if(TAG_PATTERNS.valenceHigh.test(text))v.valence=.82;
 if(TAG_PATTERNS.valenceLow.test(text))v.valence=.25;
 if(TAG_PATTERNS.vocalHigh.test(text))v.vocal=.85;
 if(TAG_PATTERNS.vocalLow.test(text))v.vocal=.08;
 const bpm=text.match(/(?:^|\D)(\d{2,3})\s*bpm/i);
 if(bpm)v.tempo=clamp((Number(bpm[1])-60)/140);
 else if(/fast|uptempo|быстр|энерг/i.test(text))v.tempo=.78;
 else if(/slow|downtempo|медлен/i.test(text))v.tempo=.25;
 const known=state.tracks[keyFor(item?.key||item?.title||item?.name)]?.vector;
 if(known){for(const d of ['energy','tempo','vocal','valence','brightness','bass'])if(Number.isFinite(known[d])&&known.audioAnalyzed)v[d]=clamp(known[d]);v.familiarity=clamp(known.familiarity);}
 return v;
}
function normalizeTrack(item,index){
 const obj=typeof item==='string'?{title:item,key:item,text:item}:item||{};
 const title=String(obj.title||obj.name||obj.text||'Трек'),key=keyFor(obj.key||title);
 const artist=String(obj.artist||obj.creator||'').trim(),tags=Array.isArray(obj.tags)?obj.tags.map(String):[];
 const track={...obj,index,title,key,artist,tags,lang:String(obj.lang||obj.language||'').toLowerCase(),vector:vectorFor({...obj,title,artist,tags})};
 catalog.set(key,track);return track;
}
function effectiveContextId(){
 const raw=String(state.activeContext||'flight');
 // Старые профили flight-day / flight-night сохраняем, но больше
 // не переключаем контекст по часам устройства автоматически.
 if(raw==='flight-day')return 'flight';
 if(raw==='flight-night')return 'night';
 return ['menu','flight','night'].includes(raw)?raw:'flight';
}
function ensureContext(){
 const id=effectiveContextId();
 if(!state.context_vecs[id])state.context_vecs[id]={...state.user_vec};
 return state.context_vecs[id];
}
function sessionVector(){
 const id=effectiveContextId();
 if(!state.session_context_vecs[id])state.session_context_vecs[id]={...(state.session_vec||baseVector())};
 return state.session_context_vecs[id];
}
function moveVector(vec,track,rate,direction=1){
 for(const d of DIMENSIONS)vec[d]=clamp(vec[d]+direction*rate*(track[d]-vec[d]));
}
function activeUserVector(){
 const context=ensureContext(),out={};
 for(const d of DIMENSIONS)out[d]=clamp(.55*state.user_vec[d]+.45*context[d]);
 return out;
}
function cosine(a,b){
 let dot=0,aa=0,bb=0;
 for(const d of DIMENSIONS){dot+=a[d]*b[d];aa+=a[d]*a[d];bb+=b[d]*b[d];}
 return aa&&bb?dot/(Math.sqrt(aa)*Math.sqrt(bb)):0;
}
function updatePendingTransition(outcome){
 const pending=state.pendingTransition;if(!pending)return;
 const id=pending.from+'>'+pending.to,context=pending.context||'flight';
 const scopedId=context+'::'+id,old=state.transitions[scopedId]||{good:0,bad:0,neutral:0,context,from:pending.from,to:pending.to};
 if(outcome==='good')old.good++;
 else if(outcome==='bad')old.bad++;
 else old.neutral++;
 old.at=Date.now();state.transitions[scopedId]=old;
 const global=state.transitions[id]||{good:0,bad:0,neutral:0};
 if(outcome==='good')global.good++;
 else if(outcome==='bad')global.bad++;
 else global.neutral++;
 global.at=Date.now();state.transitions[id]=global;state.pendingTransition=null;
}
function normalizedTags(track){
 const raw=[...(track?.tags||[]),track?.genre||'',track?.text||''].filter(Boolean).join(' ').toLowerCase();
 const parts=raw.split(/[,;|/]+|\s{2,}/).map(x=>x.trim()).filter(Boolean);
 const aliases=[
  [/ambient|эмбиент/,'ambient'],[/piano|пиано/,'piano'],[/jazz|джаз/,'jazz'],
  [/rock|рок/,'rock'],[/metal|метал/,'metal'],[/electro|electronic|edm|электрон/,'electronic'],
  [/pop|поп/,'pop'],[/dance|дэнс|танцев/,'dance'],[/acoustic|акустик/,'acoustic'],
  [/funk|фанк/,'funk'],[/disco|диско/,'disco'],[/classical|классик/,'classical'],
  [/lofi|лоу-фай/,'lofi'],[/synth|синт/,'synth'],[/soundtrack|саундтрек/,'soundtrack']
 ];
 const found=new Set();
 for(const part of parts)for(const [pattern,name] of aliases)if(pattern.test(part))found.add(name);
 for(const [pattern,name] of aliases)if(pattern.test(raw))found.add(name);
 return [...found].slice(0,8).sort();
}
function tagTasteScores(now){
 const scores=new Map(), combos=new Map();
 for(const [key,rating] of Object.entries(state.ratings||{})){
  const saved=state.tracks[key];if(!saved||typeof rating?.liked!=='boolean')continue;
  const age=Math.max(0,now-(Number(rating.at)||now)),weight=Math.exp(-age/(45*86400000));
  if(weight<.04)continue;
  const sign=rating.liked?1:-1,tags=normalizedTags(saved);
  for(const tag of tags){const entry=scores.get(tag)||{sum:0,support:0};entry.sum+=sign*weight;entry.support+=weight;scores.set(tag,entry);}
  for(let i=0;i<tags.length;i++)for(let j=i+1;j<tags.length;j++){
   const id=tags[i]+'+'+tags[j],entry=combos.get(id)||{sum:0,support:0};
   entry.sum+=sign*weight;entry.support+=weight;combos.set(id,entry);
  }
 }
 return {scores,combos};
}
function tagTasteBoost(track,taste){
 const tags=normalizedTags(track);if(!tags.length)return 0;
 let total=0,used=0;
 for(const tag of tags){
  const entry=taste.scores.get(tag);if(!entry)continue;
  const confidence=entry.support/(entry.support+2.5);
  total+=Math.max(-1,Math.min(1,entry.sum/Math.max(.75,entry.support)))*confidence;used++;
 }
 let combo=0,pairs=0;
 for(let i=0;i<tags.length;i++)for(let j=i+1;j<tags.length;j++){
  const entry=taste.combos.get(tags[i]+'+'+tags[j]);if(!entry)continue;
  const confidence=entry.support/(entry.support+3.5);
  combo+=Math.max(-1,Math.min(1,entry.sum/Math.max(.75,entry.support)))*confidence;pairs++;
 }
 return Math.max(-.14,Math.min(.14,(used?total/used*.075:0)+(pairs?combo/pairs*.065:0)));
}
function recentPreferenceVector(now){
 const sums=Object.fromEntries(DIMENSIONS.map(d=>[d,0])),weights=Object.fromEntries(DIMENSIONS.map(d=>[d,0]));
 for(const [key,rating] of Object.entries(state.ratings||{})){
  if(typeof rating?.liked!=='boolean')continue;
  const saved=state.tracks[key],vector=saved?.vector;if(!vector)continue;
  const age=Math.max(0,now-(Number(rating.at)||now)),weight=Math.exp(-age/(21*86400000));
  if(weight<.035)continue;
  const sign=rating.liked?1:-1;
  for(const d of DIMENSIONS){const value=Number(vector[d]);if(!Number.isFinite(value))continue;sums[d]+=(value-.5)*sign*weight;weights[d]+=weight;}
 }
 const result={};
 for(const d of DIMENSIONS)result[d]=clamp(.5+(weights[d]?Math.max(-.22,Math.min(.22,sums[d]/weights[d]*.55)):0));
 return result;
}
function transitionEdgeScore(edge,now){
 if(!edge)return 0;
 const good=edge.good||0,bad=edge.bad||0,total=good+bad;if(total<1)return 0;
 const age=Math.max(0,now-(edge.at||now)),decay=Math.exp(-age/(30*86400000));
 const confidence=Math.min(1,total/4)*decay,quality=(good-bad)/Math.max(1,total);
 return Math.max(-.12,Math.min(.12,quality*.12*confidence));
}
function transitionBoost(from,to,context){
 if(!from||!to||from===to)return 0;
 const now=Date.now(),global=transitionEdgeScore(state.transitions[from+'>'+to],now);
 const id=(context||'flight')+'::'+from+'>'+to,edge=state.transitions[id];
 const scoped=transitionEdgeScore(edge,now);
 const confidence=edge?Math.min(1,((edge.good||0)+(edge.bad||0))/4):0;
 return Math.max(-.14,Math.min(.14,global*(1-.8*confidence)+scoped*.8*confidence));
}
function rememberPlay(track){
 const now=Date.now(),old=state.tracks[track.key]||{};
 const context=effectiveContextId();
 const previous=[...state.history].reverse().find(entry=>(entry.context||'flight')===context);
 state.pendingTransition=previous&&previous.key!==track.key?{from:previous.key,to:track.key,context,at:now}:null;
 state.tracks[track.key]={...old,vector:{...track.vector,familiarity:clamp(old.vector?.familiarity??track.vector.familiarity)},lastPlayedAt:now,at:now,plays:(old.plays||0)+1,artist:track.artist||old.artist||''};
 state.history.push({key:track.key,artist:track.artist||'',context,at:now});state.history=state.history.slice(-60);saveState();
}
export function radioMoodLabel(mood){return MOODS[mood]||MOODS.mix;}
export function setRadioContext(contextId='flight'){
 const requested=String(contextId||'flight').slice(0,32);
 const next=requested==='flight-day'?'flight':requested==='flight-night'?'night':(['menu','flight','night'].includes(requested)?requested:'flight');
 state.activeContext=next;ensureContext();sessionVector();saveState();
}
export function setRadioFilters(filters={}){
 state.filters={...state.filters,...filters};
 if(!['any','ru','en','none'].includes(state.filters.lang))state.filters.lang='any';
 if(!['familiar','balanced','discovery'].includes(state.filters.novelty))state.filters.novelty='balanced';
 saveState();
}
export function getRadioProfile(){
 return {user_vec:{...state.user_vec},session_vec:{...sessionVector()},context:effectiveContextId(),context_vec:{...ensureContext()},contexts:Object.keys(state.context_vecs||{}),banned:state.bans.length,history:state.history.length};
}
export function rateRadioTrack(name,liked){
 const key=keyFor(name);if(!key)return;
 const track=catalog.get(key)||normalizeTrack({key,title:name,text:name},0);
 state.ratings[key]={liked:!!liked,at:Date.now()};
 const priorTrack=state.tracks[key]||{};state.tracks[key]={...priorTrack,artist:track.artist||priorTrack.artist||'',tags:track.tags?.length?track.tags:(priorTrack.tags||[]),genre:track.genre||priorTrack.genre||'',vector:{...track.vector,...(priorTrack.vector||{})},at:Date.now()};
 if(liked){
  moveVector(state.user_vec,track.vector,.12);moveVector(sessionVector(),track.vector,.35);moveVector(ensureContext(),track.vector,.12);
  const old=state.tracks[key]||{};state.tracks[key]={...old,artist:track.artist||old.artist||'',vector:{...track.vector,familiarity:clamp((old.vector?.familiarity??track.vector.familiarity)+.10)},at:Date.now()};
  state.bans=state.bans.filter(x=>x!==key);
 }else{
  moveVector(state.user_vec,track.vector,.15,-1);moveVector(sessionVector(),track.vector,.35,-1);moveVector(ensureContext(),track.vector,.15,-1);
  if(!state.bans.includes(key))state.bans.push(key);
 }
 saveState();
}
export function recordRadioEvent(event,name,currentTime=0,duration=0){
 const key=keyFor(name);if(!key)return;
 const track=catalog.get(key)||normalizeTrack({key,title:name,text:name},0),old=state.tracks[key]||{},now=Date.now();
 const seconds=Math.max(0,Number(currentTime)||0),length=Math.max(0,Number(duration)||0),ratio=length>0?clamp(seconds/length):0;
 let vector={...track.vector,...(old.vector||{})};
 if(event==='start'){rememberPlay(track);return;}
 if(event==='replay'){
  moveVector(state.user_vec,vector,.12);moveVector(sessionVector(),vector,.35);moveVector(ensureContext(),vector,.12);vector.familiarity=clamp(vector.familiarity+.10);
 }else if(event==='complete'||(event==='skip'&&ratio>=.8)){
  updatePendingTransition('good');
  moveVector(state.user_vec,vector,.04);moveVector(sessionVector(),vector,.20);moveVector(ensureContext(),vector,.04);vector.familiarity=clamp(vector.familiarity+.05);
 }else if(event==='skip'&&seconds<=10){
  updatePendingTransition('bad');
  moveVector(state.user_vec,vector,.035,-1);moveVector(sessionVector(),vector,.25,-1);moveVector(ensureContext(),vector,.10,-1);
  state.cooldowns[key]=now+15*60*1000;
 }else if(event==='skip'&&ratio>=.5){
  updatePendingTransition('neutral');moveVector(sessionVector(),vector,.025);moveVector(ensureContext(),vector,.012);
 }else if(event==='back'){
  moveVector(state.user_vec,vector,.012);moveVector(sessionVector(),vector,.04);moveVector(ensureContext(),vector,.025);
 }
 state.tracks[key]={...old,vector,at:now,completed:(old.completed||0)+(event==='complete'?1:0),skips:(old.skips||0)+(event==='skip'?1:0)};
 saveState();
}

export function recordRadioAudioFeatures(name,features={}){
 const key=keyFor(name);if(!key)return;
 const old=state.tracks[key]||{},base=old.vector||baseVector();
 const vector={...base};
 if(Number.isFinite(features.energy))vector.energy=clamp(features.energy);
 if(Number.isFinite(features.tempo))vector.tempo=clamp(features.tempo);
 if(Number.isFinite(features.valence))vector.valence=clamp(features.valence);
 if(Number.isFinite(features.brightness))vector.brightness=clamp(features.brightness);
 if(Number.isFinite(features.bass))vector.bass=clamp(features.bass);
 vector.audioAnalyzed=true;
 state.tracks[key]={...old,vector,at:Date.now(),analysisSamples:(old.analysisSamples||0)+1};
 const known=catalog.get(key);if(known)known.vector={...known.vector,...vector};
 saveState();
}

export function buildRadioQueue(items,mood='mix',filters={}){
 setRadioFilters(filters);
 const tracks=(items||[]).map(normalizeTrack),now=Date.now(),context=effectiveContextId();
 const contextHistory=state.history.filter(x=>(x.context||'flight')===context),history=contextHistory.slice(-12);
 const recentKeys=new Set(history.map(x=>x.key)),recentArtists=history.slice(-2).map(x=>x.artist).filter(Boolean),taste=tagTasteScores(now);
 const active=activeUserVector(),recent=recentPreferenceVector(now),target={};
 const session=sessionVector();
 // Краткосрочный вкус влияет постепенно, не стирая долгосрочный профиль.
 for(const d of DIMENSIONS)target[d]=clamp(.30*active[d]+.52*session[d]+.18*recent[d]);
 const allowed=tracks.filter(t=>{
  if(state.bans.includes(t.key)||(state.cooldowns[t.key]||0)>now)return false;
  if(state.filters.lang!=='any'&&state.filters.lang!=='none'&&t.lang&&t.lang!==state.filters.lang)return false;
  if(state.filters.lang==='none'&&t.vector.vocal>.25)return false;
  return true;
 });
 let candidates=allowed.filter(t=>!recentKeys.has(t.key));if(!candidates.length)candidates=allowed;
 if(!candidates.length)return [];
 const likedAudio=Object.entries(state.ratings).filter(([key,r])=>r?.liked===true).map(([key])=>state.tracks[key]?.vector).filter(v=>v?.audioAnalyzed);
 const artistFeedback=new Map();
 for(const [key,rating] of Object.entries(state.ratings)){
  const saved=state.tracks[key],artist=String(saved?.artist||'').trim().toLocaleLowerCase();
  if(!artist||typeof rating?.liked!=='boolean')continue;
  const age=Math.max(0,now-(Number(rating.at)||now)),weight=Math.exp(-age/(45*86400000));
  if(weight<.04)continue;
  const entry=artistFeedback.get(artist)||{good:0,bad:0};
  if(rating.liked)entry.good+=weight;else entry.bad+=weight;
  artistFeedback.set(artist,entry);
 }
 const recentArtistCounts=new Map();
 history.slice(-8).forEach((entry,i)=>{const artist=String(entry.artist||'').toLocaleLowerCase();if(artist)recentArtistCounts.set(artist,(recentArtistCounts.get(artist)||0)+(i>=5?1.5:1));});
 const scored=candidates.map(t=>{
  const saved=state.tracks[t.key]||{},last=Number(saved.lastPlayedAt)||0;
  const hours=last?Math.max(0,(now-last)/3600000):Infinity;
  const repeatPenalty=last ? .42*Math.exp(-hours/48) : 0;
  const artistKey=t.artist.toLocaleLowerCase(),artistRecent=recentArtistCounts.get(artistKey)||0;
  const sameArtistPenalty=Math.min(.34,artistRecent*.065);
  const familiarity=clamp(saved.vector?.familiarity??t.vector.familiarity),novelty=state.filters.novelty;
  const exploration=novelty==='discovery'?.19*(1-familiarity):novelty==='familiar'?.16*familiarity:0;
  const profileSimilarity=cosine(target,{...t.vector,familiarity});
  const acousticSimilarity=t.vector.audioAnalyzed&&likedAudio.length?Math.max(...likedAudio.map(v=>cosine(v,t.vector))):profileSimilarity;
  const similarity=(t.vector.audioAnalyzed&&likedAudio.length)?(.65*profileSimilarity+.35*acousticSimilarity):profileSimilarity;
  const artistStats=artistFeedback.get(artistKey),artistTotal=artistStats?artistStats.good+artistStats.bad:0;
  const artistAffinity=artistTotal?Math.max(-.12,Math.min(.12,(artistStats.good-artistStats.bad)/artistTotal*.12*Math.min(1,artistTotal/3))):0;
  const plays=Number(saved.plays)||0,skips=Number(saved.skips)||0,completed=Number(saved.completed)||0;
  const behaviorTotal=skips+completed;
  const behaviorAdjustment=behaviorTotal?Math.max(-.16,Math.min(.10,(completed-skips*.8)/behaviorTotal*.10*Math.min(1,behaviorTotal/4))):0;
  const previousKey=history[history.length-1]?.key;
  const transition=transitionBoost(previousKey,t.key,context);
  let score=Math.max(.01,similarity-repeatPenalty-sameArtistPenalty+exploration+transition+artistAffinity+behaviorAdjustment);
  if(mood!=='mix'&&TAGS[mood]?.test([t.title,t.artist,...t.tags].join(' ')))score+=.08;
  return {track:t,score};
 }).sort((a,b)=>b.score-a.score);
 const top=scored.slice(0,Math.min(5,scored.length)),total=top.reduce((s,x)=>s+x.score,0);
 let roll=Math.random()*total,chosen=top[0];
 for(const item of top){roll-=item.score;if(roll<=0){chosen=item;break;}}
 return [chosen.track.index,...scored.filter(x=>x.track.key!==chosen.track.key).map(x=>x.track.index)];
}
