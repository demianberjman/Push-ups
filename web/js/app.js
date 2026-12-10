// Club de las 100 — app web (pantallas y estado).
import * as E from './engine.js';
import { LIGA, teamName, crestCSS } from './teams.js';
import * as D from './data.js';
import { VAPID_PUBLIC_KEY } from './config.js';

// ---------- Utilidades ----------

const $ = s => document.querySelector(s);
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const crest = (id, cls = '') => `<i class="crest ${cls}" style="${crestCSS(id)}" aria-hidden="true"></i>`;
const MES = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
const DOW = ['Domingo', 'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado'];
const DS = ['Dom', 'Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb'];
const fmt = n => n.toLocaleString('es-AR');
const cap = s => s.charAt(0).toUpperCase() + s.slice(1);
const hhmm = d => `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
const isoDay = d => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
const store = {
  get: (k, def) => { try { const v = localStorage.getItem(k); return v === null ? def : JSON.parse(v); } catch { return def; } },
  set: (k, v) => { try { localStorage.setItem(k, JSON.stringify(v)); } catch { /* sin almacenamiento */ } },
};
function nextMonday() {
  const d = new Date(); d.setHours(0, 0, 0, 0);
  do d.setDate(d.getDate() + 1); while (d.getDay() !== 1);
  return isoDay(d);
}

// ---------- Estado ----------

const st = {
  loaded: false, error: null, user: null, member: null, team: null, members: {}, entries: [], actas: {}, comodines: [],
  season: null, now: new Date(), tab: 'hoy', progRole: null, sheet: null, modal: null,
  recovery: null,
  ob: { step: 'welcome', club: 'boc', name: '', target: 100, start: nextMonday(), code: '', newCode: null, busy: false, error: '' },
};
let unsub = null;

const startDate = () => { const [y, m, d] = st.team.start_date.split('-').map(Number); return new Date(y, m - 1, d); };
const dayStart = d => new Date(d.getFullYear(), d.getMonth(), d.getDate());
const dayIndex = d => Math.round((dayStart(d) - startDate()) / 864e5);
const today = () => dayIndex(st.now);
const dateOf = d => { const s = startDate(); return new Date(s.getFullYear(), s.getMonth(), s.getDate() + d); };
const cutoff = d => { const x = dateOf(d + 1); x.setHours(10); return x; };
const isRest = d => st.comodines.some(c => c.day === d);
const canEdit = d => d >= 0 && d <= today() && st.now < cutoff(d) && !isRest(d);
const me = () => st.member.role;
const other = r => (r === 'owner' ? 'guest' : 'owner');
const pname = r => esc(st.members[r]?.name || (r === 'owner' ? 'Jugador 1' : 'Jugador 2'));
const clubName = () => teamName(st.team.club);
function targetOf(role, d) {
  const m = st.members[role];
  if (!m || !m.targets?.length) return role === 'owner' ? 100 : 50;
  const steps = [...m.targets].sort((a, b) => a.from - b.from);
  let v = steps[0].value;
  for (const s of steps) if (s.from <= d) v = s.value;
  return v;
}
const pendingTarget = (role, d) => (st.members[role]?.targets || []).filter(s => s.from > d).sort((a, b) => a.from - b.from)[0];
const entriesOf = (role, d) => st.entries.filter(e => e.role === role && e.day === d).sort((a, b) => (a.created_at < b.created_at ? -1 : 1));
const total = (role, d) => entriesOf(role, d).reduce((s, e) => s + e.count, 0);
const input = d => E.dayInput(total('owner', d), total('guest', d), targetOf('owner', d), targetOf('guest', d), isRest(d));
const todayMatch = () => (st.season && today() >= 0 ? E.preview(st.season, today()) : null);
function comodinAvailable() {
  const t = st.now;
  return !st.comodines.some(c => { const d = dateOf(c.day); return d.getMonth() === t.getMonth() && d.getFullYear() === t.getFullYear(); });
}

// ---------- Juego ----------

function rebuild() {
  if (!st.team) return;
  const days = [];
  for (let d = 0; d < today(); d++) days.push(input(d));
  st.season = E.buildSeason(st.team.club, startDate().getDay() + 1, days, st.actas);
  for (const [k, acta] of Object.entries(st.season.newActas)) {
    const d = Number(k);
    if (st.now >= cutoff(d) && !st.actas[d]) {
      st.actas[d] = acta;
      D.saveActa(st.team.id, d, acta).catch(() => { delete st.actas[d]; });
    }
  }
  checkResult();
}

function checkResult() {
  if (st.modal || !st.season) return;
  const y = today() - 1, key = `c100-last-result-${st.team.id}`;
  if (y < 0 || y <= store.get(key, -1) || st.now < cutoff(y)) return;
  const rec = st.season.history.find(h => h.day === y);
  if (rec && rec.outcome !== 'rest') st.modal = { type: 'result', rec };
}

// ---------- Carga y sincronización ----------

async function boot() {
  render();
  try {
    st.user = await D.ensureSession();
    st.member = await D.myMembership(st.user.id);
    if (st.member) await loadAll();
  } catch {
    st.error = 'No se pudo conectar. Revisá la conexión y volvé a abrir la app.';
  }
  st.loaded = true;
  render();
  setInterval(tick, 60000);
  document.addEventListener('visibilitychange', () => { if (!document.hidden) { tick(); refresh(); } });
  window.addEventListener('online', () => D.flush().then(refresh));
}

async function loadAll() {
  const r = await D.loadTeam(st.member.team_id);
  st.team = r.team;
  st.members = Object.fromEntries(r.members.map(m => [m.role, m]));
  st.member = st.members[st.member.role] || st.member;
  const ops = D.pendingOps();
  const pendUp = new Map(ops.filter(o => o.type === 'upsertEntry').map(o => [o.row.id, o.row]));
  const pendDel = new Set(ops.filter(o => o.type === 'deleteEntry').map(o => o.id));
  st.entries = [...r.entries.filter(e => !pendDel.has(e.id) && !pendUp.has(e.id)), ...pendUp.values()];
  st.actas = Object.fromEntries(r.actas.map(a => [a.day, a.payload]));
  st.comodines = r.comodines;
  rebuild();
  if (!unsub) {
    unsub = D.subscribe(st.team.id, onRemote);
    syncDevice();
    D.myRecoveryCode().then(c => { st.recovery = c; render(); renderLayerForce(); }).catch(() => {});
  }
}
const fmtRecovery = c => (c ? `${c.slice(0, 4)}-${c.slice(4)}` : '…');

/** Guarda la zona horaria del teléfono (para los recordatorios) y renueva la suscripción de avisos. */
async function syncDevice() {
  const tz = Intl.DateTimeFormat().resolvedOptions().timeZone;
  const m = st.members[me()];
  if (tz && m && m.tz !== tz) { m.tz = tz; D.enqueue({ type: 'updateMember', teamId: st.team.id, role: me(), patch: { tz } }); }
  if (pushState() === 'on' || (pushSupported() && Notification.permission === 'granted')) {
    try { await subscribePush(); } catch { /* se reintenta al volver a abrir */ }
  }
}

// ---------- Avisos ----------

const pushSupported = () => 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window;
function pushState() {
  if (!pushSupported()) return isIOS && !standalone ? 'install' : 'unsupported';
  if (Notification.permission === 'denied') return 'denied';
  if (Notification.permission === 'granted' && store.get('c100-push-on', false)) return 'on';
  return 'off';
}
function keyBytes(b64) {
  const pad = '='.repeat((4 - (b64.length % 4)) % 4);
  const raw = atob((b64 + pad).replace(/-/g, '+').replace(/_/g, '/'));
  return Uint8Array.from(raw, c => c.charCodeAt(0));
}
async function subscribePush() {
  const reg = await navigator.serviceWorker.ready;
  const sub = (await reg.pushManager.getSubscription()) || (await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: keyBytes(VAPID_PUBLIC_KEY) }));
  await D.savePushSubscription(sub.toJSON());
  store.set('c100-push-on', true);
}
async function enablePush() {
  try {
    const perm = await Notification.requestPermission();
    if (perm !== 'granted') { toast('Sin permiso no te puedo avisar. Se activa en Ajustes del iPhone → Notificaciones.'); render(); renderLayerForce(); return; }
    await subscribePush();
    toast('Avisos activados.');
  } catch {
    toast('No se pudieron activar los avisos. Probá de nuevo con conexión.');
  }
  render(); renderLayerForce();
}
function renderLayerForce() { const l = $('#layer'); if (l) l.dataset.key = ''; renderLayer(); }

let refreshTimer = null;
function onRemote() {
  clearTimeout(refreshTimer);
  refreshTimer = setTimeout(refresh, 300);
}

async function refresh() {
  if (!st.member) return;
  try {
    await D.flush();
    await loadAll();
    st.error = null;
  } catch {
    st.error = 'Sin conexión. Lo que cargues se guarda y se manda cuando vuelva.';
  }
  detectGoals();
  render();
}

function tick() {
  const old = st.team ? today() : 0;
  st.now = new Date();
  if (st.team) { if (today() !== old) rebuild(); else checkResult(); }
  render();
}

// ---------- Goles ----------

function markGoal(d, r) {
  const k = `c100-goals-${st.team.id}`, list = store.get(k, []);
  if (!list.includes(`${d}-${r}`)) store.set(k, [...list, `${d}-${r}`].slice(-60));
}
const goalMarked = (d, r) => store.get(`c100-goals-${st.team.id}`, []).includes(`${d}-${r}`);

function detectGoals() {
  if (!st.team || today() < 0) return;
  const o = other(me()), t = today(), m = todayMatch();
  if (!m || goalMarked(t, o) || total(o, t) < targetOf(o, t)) return;
  markGoal(t, o);
  const g = E.clubGoals(input(t));
  toast(`Gol de ${pname(o)}. ${clubName()} ${g}–0 ${teamName(m.opponent)}.${g < 2 ? ' Te toca.' : ' Partido ganado.'}`);
}

function showGoal(day, before) {
  const t = targetOf(me(), day), after = total(me(), day);
  if (day !== today() || before >= t || after < t) return;
  markGoal(day, me());
  const m = todayMatch(), g = E.clubGoals(input(day));
  const el = document.createElement('div');
  el.className = 'goal';
  el.innerHTML = `<div><b>GOL</b><span style="font-weight:700;font-size:17px">de ${pname(me())} · ${esc(clubName())} ${g}–0 ${esc(teamName(m.opponent))}</span></div>`;
  document.body.appendChild(el);
  if (navigator.vibrate) navigator.vibrate(120);
  setTimeout(() => el.remove(), 1500);
  const text = `Gol de ${st.members[me()].name}. ${clubName()} ${g}–0 ${teamName(m.opponent)}.${g < 2 ? ' Te toca.' : ' Partido ganado.'}`;
  pendingGoal = text;
}
let pendingGoal = null;
/** El aviso de gol sale cuando la carga ya llegó a la base, así el otro la ve al abrir. */
function sendPendingGoal(saved) {
  if (!pendingGoal) return;
  const text = pendingGoal;
  pendingGoal = null;
  Promise.resolve(saved).then(() => D.notify('goal', text)).catch(() => {});
}

function toast(text) {
  document.querySelector('.toast')?.remove();
  const el = document.createElement('div');
  el.className = 'toast';
  el.setAttribute('role', 'status');
  el.innerHTML = `<span class="ic">100</span><span>${text}</span>`;
  document.body.appendChild(el);
  setTimeout(() => el.remove(), 4200);
}

// ---------- Cambios ----------

function entryRow(e) { return { id: e.id, team_id: e.team_id, role: e.role, day: e.day, count: e.count, created_at: e.created_at }; }

function addEntry(count, day) {
  if (!(count > 0) || !canEdit(day)) return;
  const before = total(me(), day);
  const e = { id: crypto.randomUUID(), team_id: st.team.id, role: me(), day, count, created_at: new Date().toISOString() };
  st.entries.push(e);
  rebuild(); render();
  showGoal(day, before);
  sendPendingGoal(D.enqueue({ type: 'upsertEntry', row: entryRow(e) }));
}

function updateEntry(id, count) {
  const e = st.entries.find(x => x.id === id);
  if (!e || !canEdit(e.day) || !(count > 0)) return;
  const before = total(me(), e.day);
  e.count = count;
  rebuild(); render();
  showGoal(e.day, before);
  sendPendingGoal(D.enqueue({ type: 'upsertEntry', row: entryRow(e) }));
}

function deleteEntry(id) {
  const e = st.entries.find(x => x.id === id);
  if (!e || !canEdit(e.day)) return;
  st.entries = st.entries.filter(x => x.id !== id);
  rebuild(); render();
  D.enqueue({ type: 'deleteEntry', id });
}

function useComodin() {
  if (!comodinAvailable() || today() < 0) return;
  const row = { team_id: st.team.id, day: today(), role: me() };
  st.comodines.push(row);
  rebuild(); render();
  D.enqueue({ type: 'comodin', row });
}

function saveSettings(name, target, reminders) {
  const m = st.members[me()];
  const patch = {};
  if (reminders && JSON.stringify(reminders) !== JSON.stringify(m.reminders)) patch.reminders = reminders;
  const n = name.trim().slice(0, 20);
  if (n && n !== m.name) patch.name = n;
  const from = Math.max(0, today() + 1);
  let steps = (m.targets || []).filter(s => s.from < from);
  const current = steps.length ? [...steps].sort((a, b) => a.from - b.from).at(-1).value : targetOf(me(), from);
  if (target !== current) steps = [...steps, { from, value: target }];
  if (JSON.stringify(steps) !== JSON.stringify(m.targets)) patch.targets = steps;
  if (!Object.keys(patch).length) return;
  Object.assign(m, patch);
  rebuild(); render();
  D.enqueue({ type: 'updateMember', teamId: st.team.id, role: me(), patch });
}

// ---------- Render principal ----------

const ICONS = {
  hoy: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="9"/><path d="M12 7l4 3-1.5 4.5h-5L8 10z" fill="currentColor"/></svg>',
  liga: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M4 6h16M4 12h16M4 18h16"/></svg>',
  copa: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M7 4h10v5a5 5 0 0 1-10 0zM7 6H4v1a3 3 0 0 0 3 3M17 6h3v1a3 3 0 0 1-3 3M12 14v4M8 20h8"/></svg>',
  prog: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M5 20V11M12 20V5M19 20v-6"/></svg>',
  gear: '<svg viewBox="0 0 24 24" width="19" height="19" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M4.2 4.2l2.1 2.1M17.7 17.7l2.1 2.1M2 12h3M19 12h3M4.2 19.8l2.1-2.1M17.7 6.3l2.1-2.1"/></svg>',
};

function render() {
  const app = $('#app');
  if (!st.loaded) { app.innerHTML = '<div class="loading">Cargando…</div>'; return; }
  if (!st.member || !st.team) {
    document.body.classList.remove('copa');
    app.innerHTML = `<main class="content">${onboarding()}</main>`;
    renderLayer();
    return;
  }
  const m = todayMatch();
  document.body.classList.toggle('copa', (st.tab === 'hoy' && m && E.isCopaMatch(m)) || st.tab === 'copa');
  const view = st.tab === 'hoy' ? hoy() : st.tab === 'liga' ? liga() : st.tab === 'copa' ? copa() : progreso();
  const tabs = [['hoy', 'Hoy'], ['liga', 'Liga'], ['copa', 'Copa'], ['prog', 'Progreso']]
    .map(([k, l]) => `<button data-a="tab" data-v="${k}" ${st.tab === k ? 'aria-current="page"' : ''}>${ICONS[k]}${l}</button>`).join('');
  app.innerHTML = `<main class="content">${view}</main><nav class="tabs" aria-label="Secciones">${tabs}</nav>`;
  renderLayer();
}

// ---------- Hoy ----------

function hoy() {
  const d = today();
  const head = `<div class="r" style="align-items:flex-start"><div><h1 class="h">Hoy</h1><div class="m" style="margin-top:3px">${cap(`${DOW[st.now.getDay()].toLowerCase()} ${st.now.getDate()} de ${MES[st.now.getMonth()]}`)}</div></div>
    <div style="display:flex;gap:6px;align-items:center"><button class="icon-btn" data-a="settings" aria-label="Ajustes">${ICONS.gear}</button>
    <span class="who"><i>${esc(pname(me()).charAt(0).toUpperCase())}</i>${pname(me())}</span></div></div>`;
  const err = st.error ? `<div class="card m small">${esc(st.error)}</div>` : '';
  if (d < 0) return head + err + notices() + countdown() + upcomingCard();
  if (isRest(d)) {
    return head + err + `<div class="card"><b style="font-family:var(--display);font-size:24px;text-transform:uppercase">Día de descanso</b>
      <span class="m">Hoy se usó el comodín: no se juega y no cuenta como derrota. El partido pasa al próximo día.</span></div>` + statusCard() + upcomingCard();
  }
  const m = todayMatch(), inp = input(d), g = E.clubGoals(inp), mine = me(), oth = other(mine);
  const chips = `<div style="display:flex;gap:6px;flex-wrap:wrap"><span class="chip">${esc(m.label)}</span>${m.isClassic ? '<span class="chip gold">Clásico</span>' : ''}</div>`;
  const global = m.leg === 2 && m.firstLeg
    ? `<div class="r m small" style="justify-content:center;gap:14px"><span class="n">Ida ${m.firstLeg[0]}–${m.firstLeg[1]}</span><span class="n" style="color:var(--gold)">Global ${m.firstLeg[0] + g}–${m.firstLeg[1]}</span></div>` : '';
  const score = `<div class="card" style="gap:12px;padding:14px">
    <div class="r m small"><span><span class="badge" style="background:${g === 2 ? 'var(--win)' : 'var(--loss)'}">${g === 2 ? 'GANADO' : 'EN JUEGO'}</span>&nbsp; cierra a las 00:00</span><span>${m.home ? 'Local' : 'Visitante'}</span></div>
    <div class="score"><div class="tm">${crest(st.team.club, 'l')}${esc(clubName())}</div><span class="dig">${g}–0</span><div class="tm">${crest(m.opponent, 'l')}${esc(teamName(m.opponent))}</div></div>${global}</div>`;
  const pl = r => {
    const v = E.countOf(inp, r), t = E.targetOf(inp, r), ok = v >= t, next = pendingTarget(r, d);
    return `<div style="display:grid;gap:6px"><div class="r"><b>${pname(r)}${r === mine ? '<span class="you">VOS</span>' : ''}${next ? `<span class="m small" style="font-weight:500"> · desde mañana ${next.value}</span>` : ''}</b>
      <span class="n" style="${ok ? 'color:var(--win)' : ''}">${v}<span class="m">/${t}</span>${ok ? ' · gol' : ''}</span></div>
      <div class="bar"><div style="width:${Math.min(100, (v / t) * 100)}%;background:${ok ? 'var(--win)' : 'var(--gold)'}"></div></div></div>`;
  };
  let lines;
  if (E.doneOf(inp, mine) && E.doneOf(inp, oth)) lines = [['Resultado', `Ganado · ${E.scenario(m, 2, inp)}`]];
  else if (E.doneOf(inp, mine)) lines = [[`Si ${pname(oth)} completa`, E.scenario(m, 2, inp)], ['Si no', E.scenario(m, 1, inp)]];
  else if (E.doneOf(inp, oth)) lines = [['Si completás', E.scenario(m, 2, inp)], ['Si no', E.scenario(m, 1, inp)]];
  else lines = [['Completan los dos', E.scenario(m, 2, inp)], ['Completa uno', E.scenario(m, 1, inp)], ['Ninguno', E.scenario(m, 0, inp)]];
  const scen = `<div class="card scen">${lines.map(([a, b]) => `<div class="r"><span>${a}</span><b>${b}</b></div>`).join('')}</div>`;
  const loadBtn = canEdit(d) ? '<button class="btn" data-a="load">Cargar push-ups</button>' : '';
  const invite = st.members.guest ? '' : `<div class="card"><span class="m">Falta que se una el otro jugador. Pasale este código:</span><div class="code">${esc(st.team.code)}</div><button class="btn ghost" data-a="share">Compartir el código</button></div>`;
  const comodin = comodinAvailable() && canEdit(d) ? '<button class="link" data-a="comodin">¿Enfermo o de viaje? Usar el comodín del mes</button>' : '';
  return head + err + notices() + invite + chips + score + `<div class="card">${pl('owner')}${pl('guest')}</div>` + scen + loadBtn
    + entriesCard(d, 'Lo que cargaste hoy') + yesterdayCard() + comodin + statusCard() + upcomingCard();
}

/** Tarjetas para guardar el código de recuperación y activar los avisos. */
function notices() {
  const ps = pushState(), oth = other(me());
  const pushCard = (ps === 'off' && !store.get('c100-push-later', false)) || ps === 'install'
    ? `<div class="card"><b>Activá los avisos</b><span class="m small">${ps === 'install' ? 'Para recibir avisos en el iPhone, abrí la app desde el ícono de inicio.' : `Te aviso cuando ${pname(oth)} mete su gol y te recuerdo a la noche si te falta.`}</span>
      ${ps === 'off' ? '<div class="grid2"><button class="btn ghost" data-a="push-later">Ahora no</button><button class="btn" style="font-size:18px;padding:12px" data-a="push-on">Activar</button></div>' : ''}</div>` : '';
  const recCard = st.recovery && !store.get(`c100-rec-saved-${st.team.id}`, false)
    ? `<div class="card"><b>Guardá tu código de recuperación</b><span class="m small">Si borrás la app o cambiás de teléfono, con este código volvés a tu lugar en el equipo. Sacale una captura o anotalo.</span>
      <div class="code" style="font-size:30px">${fmtRecovery(st.recovery)}</div><button class="btn ghost" data-a="rec-saved">Ya lo guardé</button></div>` : '';
  return recCard + pushCard;
}

function entriesCard(d, title) {
  const list = entriesOf(me(), d), edit = canEdit(d);
  const rows = list.length
    ? list.map(e => `<button class="row" ${edit ? `data-a="edit" data-v="${e.id}"` : 'disabled'}><span class="m n">${hhmm(new Date(e.created_at))}</span><span><b class="n">${e.count}</b> push-ups</span>${edit ? '<span class="ed">Editar</span>' : '<span></span>'}</button>`).join('')
    : '<span class="m small">Todavía no cargaste nada.</span>';
  return `<div class="card"><div class="r"><b>${title}</b><span class="n">${total(me(), d)}</span></div><div class="list">${rows}</div>
    ${list.length && edit ? '<span class="m small">Tocá una carga para corregirla o borrarla.</span>' : ''}</div>`;
}

function yesterdayCard() {
  const y = today() - 1;
  if (y < 0 || !canEdit(y)) return '';
  return `<div class="card"><b>Hasta las 10:00 podés corregir lo de ayer</b>
    <span class="m small">Ayer cargaste ${total(me(), y)} de ${targetOf(me(), y)}.</span>
    <button class="btn ghost" data-a="load-y">Cargar en ayer</button></div>${entriesOf(me(), y).length ? entriesCard(y, 'Lo que cargaste ayer') : ''}`;
}

function countdown() {
  const s = startDate();
  const guest = st.members.guest;
  return `<div class="card"><div style="display:flex;gap:12px;align-items:center">${crest(st.team.club, 'l')}<div><b style="font-family:var(--display);font-size:26px;text-transform:uppercase">${esc(clubName())}</b>
    <div class="m">Arranca el ${DOW[s.getDay()].toLowerCase()} ${s.getDate()} de ${MES[s.getMonth()]}</div></div></div>
    ${guest ? `<span class="m">${pname('owner')} y ${pname('guest')} ya están en el equipo.</span>`
    : `<span class="m">Falta que se una el otro jugador. Pasale este código:</span><div class="code">${esc(st.team.code)}</div><button class="btn ghost" data-a="share">Compartir el código</button>`}</div>`;
}

function statusCard() {
  const s = st.season;
  if (!s) return '';
  let liga, cup;
  if (s.liga.phase === 'regular') liga = `${E.position(s.liga.table, st.team.club)}° · ${s.liga.table[st.team.club].pts} pts`;
  else if (s.liga.phase === 'playoffs') liga = s.liga.playoff?.alive ? `Playoffs · ${E.PO_NAMES[s.liga.playoff.round]}` : 'Afuera de los playoffs';
  else liga = 'Nuevo torneo el lunes';
  const c = s.copa;
  if (c.finished) cup = c.champion ? 'Campeón' : `Próxima edición: ${DS[dateOf(c.nextStart).getDay()]} ${dateOf(c.nextStart).getDate()}`;
  else if (today() < c.start) cup = `Arranca el ${DS[dateOf(c.start).getDay()].toLowerCase()} ${dateOf(c.start).getDate()}`;
  else cup = c.stage < 6 ? 'Fase de grupos' : E.ROUND_NAMES[E.roundKey(c.stage)];
  return `<div class="card" style="gap:6px"><b>Cómo vienen</b>
    <div class="r small"><span class="m">Liga</span><span>${liga}</span></div>
    <div class="r small"><span class="m">Libertadores</span><span>${cup}</span></div>
    <div class="r small"><span class="m">Invicto</span><span class="n">${s.unbeaten} días</span></div></div>`;
}

function upcomingCard() {
  if (!st.season) return '';
  const t = today();
  // Antes del primer día: el partido del día 0 y los dos siguientes, como si se jugaran en orden.
  const items = t < 0
    ? [{ day: 0, match: E.preview(st.season, 0) }, ...E.upcoming(st.season, 0, 2, input(0))]
    : E.upcoming(st.season, t, 3, input(t));
  const rows = items.map(({ day, match: m }) => {
    const dt = dateOf(day), copa = E.isCopaMatch(m);
    return `<div class="row"><span class="m small">${DS[dt.getDay()]} ${dt.getDate()}</span><span class="comp ${copa ? 'c' : m.comp === 'friendly' ? 'a' : 'l'}">${copa ? 'COPA' : m.comp === 'friendly' ? 'AMIST.' : 'LIGA'}</span>
      <span class="tm-name">${crest(m.opponent, 's')}${m.isClassic ? '<b style="color:var(--gold)">Clásico</b>' : esc(teamName(m.opponent))}</span><span class="m small">${esc(m.short)}</span></div>`;
  }).join('');
  return `<div class="card"><b>Próximos días</b><div class="up">${rows}</div></div>`;
}

// ---------- Liga y Copa ----------

function tableRows(table, header) {
  const order = E.sortTable(table), club = st.team.club;
  const rows = order.map((id, i) => {
    const x = table[id], dg = x.gf - x.gc, mine = id === club;
    const cut = header === 'Equipo' && i === 8 ? '<div class="cut">Arriba: juegan los playoffs</div>' : '';
    return `${cut}<div class="tr${mine ? ' me' : ''}"><span class="n" style="color:${mine ? 'var(--gold)' : 'var(--mute)'}">${i + 1}</span><span class="tm-name">${crest(id, 's')}${mine ? `<b>${esc(teamName(id))}</b>` : esc(teamName(id))}</span>
      <span>${x.pj}</span><span>${dg > 0 ? '+' : ''}${dg}</span><span style="${mine ? 'color:var(--gold)' : ''}">${x.pts}</span></div>`;
  }).join('');
  return `<div class="tbl"><div class="tr m small" style="font-size:10px"><span>#</span><span>${header}</span><span>PJ</span><span>DG</span><span>PTS</span></div>${rows}</div>`;
}

function liga() {
  const s = st.season, L = s.liga;
  const phase = L.phase === 'regular' ? `Torneo ${L.torneo} · Fecha ${L.fecha + 1} de ${E.FECHAS}`
    : L.phase === 'playoffs' ? `Torneo ${L.torneo} · Playoffs` : `Nuevo torneo el ${DS[dateOf(L.nextStart).getDay()].toLowerCase()} ${dateOf(L.nextStart).getDate()}`;
  let po = '';
  if (L.playoff) {
    const p = L.playoff;
    po = `<div class="card"><b>Playoffs</b>${p.champion ? `<div class="r"><span class="m">Campeón</span><span class="tm-name">${crest(p.champion, 's')}<b style="color:var(--gold)">${esc(teamName(p.champion))}</b></span></div>`
      : `<span class="m small">${E.PO_NAMES[p.round]}</span>${p.pairs.map(x => `<div class="tm-name small" style="font-weight:${x.includes(st.team.club) ? 700 : 400}">${crest(x[0], 's')}${esc(teamName(x[0]))} <span class="m">vs</span> ${crest(x[1], 's')}${esc(teamName(x[1]))}</div>`).join('')}
      ${p.alive ? '' : `<span class="m small">${esc(clubName())} quedó afuera. Hasta el próximo torneo, los días de Liga son amistosos.</span>`}`}</div>`;
  }
  return `<div class="r" style="align-items:baseline"><h1 class="h">Liga</h1><span class="m small">${phase}</span></div>${po}
    <div class="card">${tableRows(L.table, 'Equipo')}</div>
    <span class="m small">Los partidos entre los otros equipos se simulan según la fuerza de cada uno. El de ${esc(clubName())} depende solo de ustedes.</span>`;
}

function copa() {
  const s = st.season, c = s.copa, club = st.team.club;
  let banner = '';
  if (c.champion) banner = `<div class="card"><b style="font-family:var(--display);font-size:26px;color:var(--gold);text-transform:uppercase">¡Campeones de América!</b><span class="m">La próxima edición arranca el ${dateOf(c.nextStart).getDate()} de ${MES[dateOf(c.nextStart).getMonth()]}.</span></div>`;
  else if (c.finished) banner = `<div class="card"><b>${c.eliminatedIn === 'la final' ? 'Subcampeones' : 'Afuera de la Copa'}</b><span class="m small">${c.eliminatedIn === 'la final' ? 'Perdieron la final.' : `Quedaron eliminados en ${esc(c.eliminatedIn)}.`} La próxima edición arranca el ${dateOf(c.nextStart).getDate()} de ${MES[dateOf(c.nextStart).getMonth()]}. Mientras tanto, los martes y jueves son días de Liga.</span></div>`;
  else if (today() < c.start) banner = `<div class="card m small">Arranca el ${dateOf(c.start).getDate()} de ${MES[dateOf(c.start).getMonth()]}. Se juega los martes y jueves.</div>`;
  const groupDone = c.stage >= 6 || c.eliminatedIn === 'la fase de grupos';
  const pos = E.position(c.table, club);
  const step = (cls, title, sub, right) => `<div class="step ${cls}"><span class="dot"></span><span><b>${title}</b>${sub ? ` <span class="m small">· ${esc(sub)}</span>` : ''}</span><span class="n small">${right || ''}</span></div>`;
  const ko = r => {
    const name = E.ROUND_NAMES[r], rival = c.opp[r], lg = c.log[r];
    if (lg && lg.won !== undefined) { const sc = lg.global || lg.first; return step(lg.won ? 'done' : 'out', name, rival ? teamName(rival) : '', `${sc[0]}–${sc[1]} ${lg.won ? '✓' : '✗'}`); }
    if (lg && lg.first) return step('now', name, teamName(rival), `ida ${lg.first[0]}–${lg.first[1]}`);
    if (c.finished || !c.alive) return step('', name, '', '');
    const reached = c.stage >= { o: 6, q: 8, s: 10, f: 12 }[r];
    return step(reached ? 'now' : '', name, reached && rival ? teamName(rival) : 'a definir', r === 'f' ? 'sábado' : '');
  };
  return `<div class="r" style="align-items:baseline"><h1 class="h gold">Libertadores</h1><span class="m small">Edición ${c.edition}</span></div>${banner}
    <div class="card">${tableRows(c.table, 'Grupo')}</div>
    <div class="card ladder">${step(groupDone ? (pos <= 2 ? 'done' : 'out') : 'now', 'Grupos', groupDone ? `${pos}° con ${c.table[club].pts}` : 'en juego', '')}${['o', 'q', 's', 'f'].map(ko).join('')}</div>
    <div class="card" style="grid-template-columns:auto 1fr;align-items:center;gap:12px"><svg width="30" height="34" viewBox="0 0 26 30" aria-hidden="true"><path d="M5 2h16v8a8 8 0 0 1-16 0z" fill="#F5B800"/><path d="M5 5H1v3a5 5 0 0 0 5 5M21 5h4v3a5 5 0 0 1-5 5" stroke="#F5B800" stroke-width="2" fill="none"/><rect x="11" y="17" width="4" height="6" fill="#F5B800"/><rect x="6" y="23" width="14" height="5" rx="1" fill="#F5B800"/></svg>
      <span><b>Vitrina</b><br><span class="m">Libertadores ${s.titles.copa} · Ligas ${s.titles.liga}</span></span></div>
    <span class="m small">Penales: en un empate de eliminación directa ganan si entre los dos llegaron al 75% de la suma de los objetivos del día.</span>`;
}

// ---------- Progreso ----------

function progreso() {
  const r = st.progRole || me(), t = today(), base = targetOf(r, Math.max(0, t));
  const seg = `<div class="seg" role="group" aria-label="Ver progreso de"><button data-a="prog-role" data-v="owner" aria-pressed="${r === 'owner'}">${pname('owner')}</button><button data-a="prog-role" data-v="guest" aria-pressed="${r === 'guest'}">${pname('guest')}</button></div>`;
  const head = `<div class="r"><h1 class="h">Progreso</h1>${seg}</div>`;
  if (t < 0) return head + '<div class="card m">Cuando arranque el torneo vas a ver acá tus días cumplidos y tus push-ups.</div>';
  const days = [];
  for (let d = 0; d <= t; d++) if (!isRest(d)) days.push({ day: d, total: total(r, d), target: targetOf(r, d), today: d === t });
  days.forEach(x => { x.met = x.total >= x.target; });
  const closed = days.filter(x => !x.today);
  let run = 0, best = 0;
  for (const x of closed) { run = x.met ? run + 1 : 0; best = Math.max(best, run); }
  const td = days.find(x => x.today), current = run + (td && td.met ? 1 : 0);
  best = Math.max(best, current);
  const pct = closed.length ? Math.round((closed.filter(x => x.met).length / closed.length) * 100) : 0;
  const last = days.slice(-14), mx = Math.max(base * 1.3, ...last.map(x => x.total));
  const bars = last.map(x => `<div><b style="height:${Math.max(2, (x.total / mx) * 100)}%;background:${x.met ? 'var(--gold)' : 'var(--unmet)'};${x.today ? 'opacity:.6' : ''}"></b><span>${x.today ? 'hoy' : dateOf(x.day).getDate()}</span></div>`).join('');
  const ref = dateOf(t), inMonth = days.filter(x => dateOf(x.day).getMonth() === ref.getMonth() && dateOf(x.day).getFullYear() === ref.getFullYear());
  const mClosed = inMonth.filter(x => !x.today), mTot = inMonth.reduce((s, x) => s + x.total, 0), mMet = mClosed.filter(x => x.met).length;
  const tot = days.reduce((s, x) => s + x.total, 0);
  const marks = [1000, 2500, 5000, 10000, 20000, 36500].map(v => Math.max(100, Math.round((v * base) / 100 / 50) * 50));
  const nx = marks.find(v => v > tot) || marks.at(-1), pv = [0, ...marks].filter(v => v <= tot).at(-1);
  return head + `<div class="card" style="gap:6px"><span class="m small n" style="font-weight:500;letter-spacing:.06em">DÍAS SEGUIDOS CUMPLIENDO · ${pname(r).toUpperCase()}</span>
      <div class="r" style="align-items:baseline"><span class="n" style="font-size:46px;line-height:1">${current}</span><span class="m">mejor racha: ${best}</span></div>
      <span class="m small">${td && !td.met ? `Hoy todavía no cuenta: faltan ${td.target - td.total}.` : 'Hoy ya está.'} Cumplió el ${pct}% de los días desde que empezaron.</span></div>
    <div class="card"><div class="r"><b>Push-ups por día</b><span class="m n small" style="font-size:10px">objetivo ${base}</span></div>
      <div class="vbars"><i style="bottom:calc(16px + ${base / mx} * (100% - 16px))"></i>${bars}</div></div>
    <div class="grid2"><div class="card" style="gap:2px"><span class="m small">${cap(MES[ref.getMonth()])}</span><span class="n" style="font-size:22px">${fmt(mTot)}</span><span class="m small">push-ups</span></div>
      <div class="card" style="gap:2px"><span class="m small">Días cumplidos</span><span class="n" style="font-size:22px">${mMet}<span class="m" style="font-size:14px">/${mClosed.length}</span></span><span class="m small">${mClosed.length ? `${Math.round((mMet / mClosed.length) * 100)}% del mes` : '–'}</span></div></div>
    <div class="card"><div class="r"><b>Desde que empezaron</b><span class="n">${fmt(tot)}</span></div>
      <div class="bar"><div style="width:${Math.min(100, ((tot - pv) / Math.max(1, nx - pv)) * 100)}%;background:var(--gold)"></div></div>
      <span class="m small">Próximo hito: ${fmt(nx)} push-ups. Faltan ${fmt(Math.max(0, nx - tot))}.</span></div>`;
}

// ---------- Armado inicial ----------

const isIOS = /iPhone|iPad|iPod/.test(navigator.userAgent);
const standalone = window.matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;

function onboarding() {
  const o = st.ob;
  const err = o.error ? `<div class="card" style="color:var(--loss)">${esc(o.error)}</div>` : st.error ? `<div class="card m">${esc(st.error)}</div>` : '';
  const profile = `<div class="card"><label class="m small" for="ob-name">Tu nombre</label>
      <input id="ob-name" class="field" maxlength="20" autocomplete="off" placeholder="Por ejemplo, Papá" value="${esc(o.name)}">
      <div class="r"><span><b>Objetivo por día</b><br><span class="m small">Entre 10 y 100</span></span>
      <div class="mini"><button data-a="ob-t" data-v="-5" aria-label="Bajar objetivo">−</button><output class="n">${o.target}</output><button data-a="ob-t" data-v="5" aria-label="Subir objetivo">+</button></div></div></div>`;
  if (isIOS && !standalone && !store.get('c100-browser-ok', false)) {
    return `<div class="hero"><h1>Club de las 100</h1>
      <span class="m" style="font-size:17px">Primero instalala en el iPhone, así queda con su ícono y no perdés tu equipo.</span>
      <div class="card"><b>1.</b> Tocá el botón Compartir de Safari (el cuadrado con la flecha).<br><b>2.</b> Elegí "Agregar a inicio".<br><b>3.</b> Abrila desde el ícono nuevo.</div>
      <span class="m small">Lo que hagas en Safari no pasa a la app instalada: si armás el equipo acá, después no lo vas a ver desde el ícono.</span>
      <button class="link" data-a="browser-ok">Seguir en el navegador igual</button></div>`;
  }
  switch (o.step) {
    case 'club':
      return `<h1 class="h">¿De qué club son?</h1>${err}<div class="clubs">${LIGA.map(t => `<button data-a="ob-club" data-v="${t.id}" aria-pressed="${o.club === t.id}">${crest(t.id)}${esc(t.name)}</button>`).join('')}</div>
        <button class="btn" data-a="ob-go" data-v="profile">Seguir</button><button class="btn ghost" data-a="ob-go" data-v="welcome">Volver</button>`;
    case 'profile':
      return `<h1 class="h">Tus datos</h1>${err}${profile}<button class="btn" data-a="ob-go" data-v="start">Seguir</button><button class="btn ghost" data-a="ob-go" data-v="club">Volver</button>`;
    case 'start':
      return `<h1 class="h">¿Cuándo arrancan?</h1>${err}<span class="m">Conviene un lunes: así la primera noche de Copa es el martes.</span>
        <div class="card"><label class="m small" for="ob-start">Primer día</label><input id="ob-start" class="field" type="date" min="${isoDay(new Date())}" value="${o.start}"></div>
        <button class="btn" data-a="ob-create" ${o.busy ? 'disabled' : ''}>${o.busy ? 'Creando…' : 'Crear equipo'}</button><button class="btn ghost" data-a="ob-go" data-v="profile">Volver</button>`;
    case 'join':
      return `<h1 class="h">Unirte al equipo</h1>${err}<div class="card"><label class="m small" for="ob-code">Código que te pasaron</label>
        <input id="ob-code" class="field" maxlength="6" autocomplete="off" autocapitalize="characters" style="font-family:var(--mono);letter-spacing:.2em;text-transform:uppercase" value="${esc(o.code)}"></div>
        ${profile}<button class="btn" data-a="ob-join" ${o.busy ? 'disabled' : ''}>${o.busy ? 'Uniéndote…' : 'Unirme'}</button><button class="btn ghost" data-a="ob-go" data-v="welcome">Volver</button>`;
    case 'recover':
      return `<h1 class="h">Volver a tu equipo</h1>${err}<div class="card"><label class="m small" for="ob-rec">Tu código de recuperación</label>
        <input id="ob-rec" class="field" maxlength="9" autocomplete="off" autocapitalize="characters" placeholder="XXXX-XXXX" style="font-family:var(--mono);letter-spacing:.15em;text-transform:uppercase" value="${esc(o.rec || '')}">
        <span class="m small">Está en Ajustes de la app, en el teléfono donde la usabas. Si no lo tenés, pedíselo al que armó la app.</span></div>
        <button class="btn" data-a="ob-recover" ${o.busy ? 'disabled' : ''}>${o.busy ? 'Buscando…' : 'Volver a mi lugar'}</button><button class="btn ghost" data-a="ob-go" data-v="welcome">Volver</button>`;
    default:
      return `<div class="hero"><h1>Club de las 100</h1><span class="m" style="font-size:17px">Un partido por día entre los dos. Cada uno que completa sus push-ups mete un gol para el equipo.</span></div>
        ${err}<button class="btn" data-a="ob-go" data-v="club">Crear equipo</button><button class="btn ghost" data-a="ob-go" data-v="join">Tengo un código de equipo</button>
        <button class="link" data-a="ob-go" data-v="recover">Ya tenía equipo (borré la app o cambié de teléfono)</button>`;
  }
}

// ---------- Capas: carga, ajustes y resultado ----------

function renderLayer() {
  let layer = $('#layer');
  if (!layer) { layer = document.createElement('div'); layer.id = 'layer'; document.body.appendChild(layer); }
  const key = JSON.stringify([st.sheet, st.modal && st.modal.rec && st.modal.rec.day, st.modal && st.modal.type]);
  if (layer.dataset.key === key) return;
  layer.dataset.key = key;
  layer.innerHTML = st.sheet ? sheetHTML() : st.modal ? modalHTML() : '';
  const inp = $('#sv');
  if (inp) inp.addEventListener('input', () => setSheetValue(parseInt(inp.value.replace(/\D/g, ''), 10) || 0, false));
}

function sheetHTML() {
  const s = st.sheet;
  if (s.type === 'settings') return settingsHTML();
  if (s.type === 'comodin') {
    return `<div class="sheet-bg" data-a="close"><div class="sheet" role="dialog" aria-label="Usar comodín"><span class="grab"></span>
      <b style="font-family:var(--display);font-size:24px;text-transform:uppercase">¿Usar el comodín de este mes?</b>
      <span class="m">Hoy no se juega y no cuenta como derrota. Hay uno por mes para los dos.</span>
      <button class="btn" data-a="comodin-ok">Usar comodín hoy</button><button class="btn ghost" data-a="close">Cancelar</button></div></div>`;
  }
  const d = s.day, entry = s.entryId ? st.entries.find(e => e.id === s.entryId) : null;
  const t = targetOf(me(), d), others = total(me(), d) - (entry ? entry.count : 0), left = Math.max(0, t - others);
  const prefix = d === today() ? 'Llevás' : 'Ayer llevás';
  const sub = entry ? `Sin esta carga, ${prefix.toLowerCase()} ${others} de ${t}` : `${prefix} ${others} de ${t}${left > 0 ? ` · te faltan ${left}` : ' · ya completaste'}`;
  return `<div class="sheet-bg" data-a="close"><div class="sheet" role="dialog" aria-label="${entry ? 'Editar carga' : 'Cargar push-ups'}"><span class="grab"></span>
    <div class="r"><b style="font-family:var(--display);font-size:24px;text-transform:uppercase">${entry ? 'Editar carga' : 'Cargar push-ups'}</b><button class="icon-btn" data-a="close" aria-label="Cerrar">✕</button></div>
    <div class="m" style="text-align:center">${sub}</div>
    <div class="stepper"><button data-a="sv-add" data-v="-5" aria-label="Restar 5">−</button><input id="sv" inputmode="numeric" pattern="[0-9]*" aria-label="Cantidad de push-ups" value="${s.value || ''}" placeholder="0"><button data-a="sv-add" data-v="5" aria-label="Sumar 5">+</button></div>
    <div class="qk">${[10, 25, 50].map(n => `<button data-a="sv-add" data-v="${n}">+${n}</button>`).join('')}</div>
    ${!entry && left > 0 ? `<button class="btn ghost" data-a="sv-left" data-v="${left}">Cargar las ${left} que me faltan</button>` : ''}
    <button class="btn" id="sv-save" data-a="sv-save" ${s.value > 0 ? '' : 'disabled'}>${s.value > 0 ? `Guardar ${s.value}` : 'Guardar'}</button>
    ${entry ? '<button class="btn danger" data-a="sv-del">Borrar esta carga</button>' : ''}</div></div>`;
}

function setSheetValue(v, redraw = true) {
  st.sheet.value = Math.max(0, Math.min(300, v));
  const inp = $('#sv'), btn = $('#sv-save');
  if (inp && redraw) inp.value = st.sheet.value || '';
  if (btn) { btn.disabled = !(st.sheet.value > 0); btn.textContent = st.sheet.value > 0 ? `Guardar ${st.sheet.value}` : 'Guardar'; }
}

function settingsHTML() {
  const s = st.sheet, cur = targetOf(me(), Math.max(0, today()));
  const note = s.target === cur ? `Hoy: ${cur}` : `Hoy sigue en ${cur}. Desde mañana: ${s.target}.`;
  const g = st.members.guest;
  return `<div class="sheet-bg" data-a="close"><div class="sheet" role="dialog" aria-label="Ajustes"><span class="grab"></span>
    <div class="r"><b style="font-family:var(--display);font-size:24px;text-transform:uppercase">Ajustes</b><button class="icon-btn" data-a="close" aria-label="Cerrar">✕</button></div>
    <div class="card" style="background:var(--card2)"><label class="m small" for="set-name">Tu nombre</label><input id="set-name" class="field" maxlength="20" value="${esc(s.name)}">
      <div class="r"><span><b>Objetivo por día</b><br><span class="m small" id="set-note">${note}</span></span>
      <div class="mini"><button data-a="set-t" data-v="-5" aria-label="Bajar objetivo">−</button><output class="n" id="set-t">${s.target}</output><button data-a="set-t" data-v="5" aria-label="Subir objetivo">+</button></div></div>
      <span class="m small">El objetivo va de 10 a 100. Un cambio arranca al día siguiente, para no cambiar las reglas en medio de un partido.</span></div>
    <div class="card" style="background:var(--card2)"><div class="r"><span class="tm-name">${crest(st.team.club)}<b>${esc(clubName())}</b></span><span class="m small">Código: <b class="n" style="color:var(--gold)">${esc(st.team.code)}</b></span></div>
      <div class="r small"><span class="m">${pname('owner')}</span><span>${targetOf('owner', Math.max(0, today()))} por día</span></div>
      <div class="r small"><span class="m">${g ? pname('guest') : 'Invitado'}</span><span>${g ? `${targetOf('guest', Math.max(0, today()))} por día` : 'todavía no se unió'}</span></div>
      <div class="r small"><span class="m">Comodín del mes</span><span>${comodinAvailable() ? 'disponible' : 'ya usado'}</span></div>
      ${g ? '' : '<button class="btn ghost" data-a="share">Compartir el código</button>'}</div>
    ${pushSettings()}
    <div class="card" style="background:var(--card2)"><div class="r"><b>Tu código de recuperación</b><b class="n" style="color:var(--gold)">${fmtRecovery(st.recovery)}</b></div>
      <span class="m small">Si borrás la app o cambiás de teléfono, entrá con "Ya tenía equipo" y este código. Es personal: no lo compartas.</span></div>
    <button class="btn" data-a="set-save">Guardar</button></div></div>`;
}

function pushSettings() {
  const ps = pushState(), m = st.members[me()];
  const r = m.reminders && m.reminders.length ? m.reminders : [1200, 1380];
  const t = v => `${String(Math.floor(v / 60)).padStart(2, '0')}:${String(v % 60).padStart(2, '0')}`;
  const status = {
    on: 'Activados.', off: 'Desactivados.', denied: 'Bloqueados: se activan en Ajustes del iPhone → Notificaciones → Club 100.',
    install: 'Para recibir avisos en el iPhone, abrí la app desde el ícono de inicio.', unsupported: 'Este navegador no recibe avisos.',
  }[ps];
  return `<div class="card" style="background:var(--card2)"><div class="r"><b>Avisos</b><span class="m small">${status}</span></div>
    ${ps === 'off' ? '<button class="btn ghost" data-a="push-on">Activar avisos</button>' : ''}
    ${ps === 'on' ? '<button class="btn ghost" data-a="push-test">Mandarme un aviso de prueba</button>' : ''}
    <div class="r small"><label class="m" for="set-r1">Primer recordatorio</label><input id="set-r1" class="field" style="width:auto;padding:6px 10px;font-size:16px" type="time" step="900" value="${t(r[0])}"></div>
    <div class="r small"><label class="m" for="set-r2">Último recordatorio</label><input id="set-r2" class="field" style="width:auto;padding:6px 10px;font-size:16px" type="time" step="900" value="${t(r[r.length - 1])}"></div>
    <span class="m small">Solo suenan los días que todavía no completaste. Se envían en el cuarto de hora del horario elegido.</span></div>`;
}

function modalHTML() {
  const rec = st.modal.rec, m = rec.match, copa = E.isCopaMatch(m) || rec.title;
  const v = { win: ['GANARON', 'var(--win)'], draw: ['EMPATARON', 'var(--draw)'], loss: ['PERDIERON', 'var(--loss)'] }[rec.outcome];
  const dt = dateOf(rec.day), inp = rec.input;
  const pl = r => `<div class="r"><span class="m">${pname(r)}</span><span class="n">${E.countOf(inp, r)}/${E.targetOf(inp, r)}${E.doneOf(inp, r) ? ' · gol' : ''}</span></div>`;
  return `<div class="modal-bg"><div class="modal${copa ? ' gold' : ''}" role="dialog" aria-label="Resultado final">
    <div class="r"><span class="chip${copa ? ' gold' : ''}">${esc(m.label)}</span><span class="badge" style="background:${v[1]}">${v[0]}</span></div>
    ${rec.title ? `<div style="text-align:center;font-family:var(--display);font-weight:800;font-size:34px;color:var(--gold);text-transform:uppercase;line-height:1">${rec.title === 'copa' ? '¡Campeones de América!' : '¡Campeones de la Liga!'}</div>` : ''}
    <div class="m" style="text-align:center">Final · ${DOW[dt.getDay()].toLowerCase()} ${dt.getDate()} de ${MES[dt.getMonth()]}</div>
    <div class="score"><div class="tm">${crest(st.team.club, 'l')}${esc(clubName())}</div><span class="dig">${rec.goalsFor}–${rec.goalsAgainst}</span><div class="tm">${crest(m.opponent, 'l')}${esc(teamName(m.opponent))}</div></div>
    <div class="card" style="background:rgba(255,255,255,.05)">${pl('owner')}${pl('guest')}</div>
    <div style="display:grid;gap:6px">${rec.lines.map(l => `<span>${esc(l)}</span>`).join('')}<span class="m">Invicto: ${rec.unbeaten} ${rec.unbeaten === 1 ? 'día' : 'días'}.</span></div>
    <button class="btn" data-a="result-ok">Ir a hoy</button></div></div>`;
}

// ---------- Eventos ----------

document.addEventListener('click', async ev => {
  const el = ev.target.closest('[data-a]');
  if (!el) return;
  const a = el.dataset.a, v = el.dataset.v;
  if (a === 'close' && el.classList.contains('sheet-bg') && ev.target !== el) return; // tocar adentro de la hoja no la cierra
  const o = st.ob;
  switch (a) {
    case 'tab': st.tab = v; window.scrollTo(0, 0); render(); break;
    case 'settings': st.sheet = { type: 'settings', name: st.members[me()].name, target: pendingTarget(me(), today())?.value ?? targetOf(me(), Math.max(0, today())) }; renderLayer(); break;
    case 'load': st.sheet = { type: 'load', day: today(), value: 0 }; renderLayer(); break;
    case 'load-y': st.sheet = { type: 'load', day: today() - 1, value: 0 }; renderLayer(); break;
    case 'edit': { const e = st.entries.find(x => x.id === v); if (e) { st.sheet = { type: 'load', day: e.day, entryId: e.id, value: e.count }; renderLayer(); } break; }
    case 'close': st.sheet = null; renderLayer(); break;
    case 'sv-add': setSheetValue((st.sheet.value || 0) + Number(v)); break;
    case 'sv-left': addEntry(Number(v), st.sheet.day); st.sheet = null; renderLayer(); break;
    case 'sv-save': {
      const s = st.sheet; st.sheet = null; renderLayer();
      if (s.entryId) updateEntry(s.entryId, s.value); else addEntry(s.value, s.day);
      break;
    }
    case 'sv-del': { const id = st.sheet.entryId; st.sheet = null; renderLayer(); deleteEntry(id); break; }
    case 'comodin': st.sheet = { type: 'comodin' }; renderLayer(); break;
    case 'comodin-ok': st.sheet = null; renderLayer(); useComodin(); break;
    case 'set-t': {
      st.sheet.target = Math.max(10, Math.min(100, st.sheet.target + Number(v)));
      $('#set-t').textContent = st.sheet.target;
      const cur = targetOf(me(), Math.max(0, today()));
      $('#set-note').textContent = st.sheet.target === cur ? `Hoy: ${cur}` : `Hoy sigue en ${cur}. Desde mañana: ${st.sheet.target}.`;
      break;
    }
    case 'set-save': {
      const name = $('#set-name').value, target = st.sheet.target;
      const mins = ['#set-r1', '#set-r2'].map(id => $(id)?.value).filter(Boolean).map(v => { const [h, mi] = v.split(':').map(Number); return h * 60 + mi; });
      const reminders = [...new Set(mins)].sort((x, y) => x - y);
      st.sheet = null; renderLayer(); saveSettings(name, target, reminders.length ? reminders : null); toast('Ajustes guardados.'); break;
    }
    case 'push-on': enablePush(); break;
    case 'push-test': D.notify('test').then(r => toast(r && r.sent ? 'Te mandé un aviso de prueba.' : 'No llegó: volvé a activar los avisos.')).catch(() => toast('No se pudo mandar la prueba.')); break;
    case 'push-later': store.set('c100-push-later', true); render(); break;
    case 'share': {
      const text = `Sumate a nuestro equipo en Club de las 100. Instalá la app desde ${location.origin}${location.pathname} y entrá con el código ${st.team.code}`;
      try { if (navigator.share) await navigator.share({ text }); else { await navigator.clipboard.writeText(text); toast('Copiado. Pegalo en WhatsApp.'); } } catch { /* cancelado */ }
      break;
    }
    case 'result-ok': store.set(`c100-last-result-${st.team.id}`, st.modal.rec.day); st.modal = null; renderLayer(); break;
    case 'prog-role': st.progRole = v; render(); break;
    case 'browser-ok': store.set('c100-browser-ok', true); render(); break;
    case 'ob-go': readOb(); if (v === 'start' && !o.name.trim()) { o.error = 'Poné tu nombre.'; render(); break; } o.error = ''; o.step = v; window.scrollTo(0, 0); render(); break;
    case 'ob-club': o.club = v; render(); break;
    case 'ob-t': readOb(); o.target = Math.max(10, Math.min(100, o.target + Number(v))); render(); break;
    case 'ob-create': {
      readOb(); if (o.busy) break;
      o.busy = true; o.error = ''; render();
      try {
        await D.createTeam(o.club, o.start, o.name.trim(), o.target);
        st.member = await D.myMembership(st.user.id);
        await loadAll();
      } catch (e) { o.error = e.message || 'No se pudo crear el equipo.'; }
      o.busy = false; render(); break;
    }
    case 'ob-recover': {
      readOb(); if (o.busy) break;
      if ((o.rec || '').replace(/[^A-Za-z0-9]/g, '').length !== 8) { o.error = 'El código de recuperación tiene 8 letras y números.'; render(); break; }
      o.busy = true; o.error = ''; render();
      try {
        await D.recover(o.rec);
        st.member = await D.myMembership(st.user.id);
        store.set('c100-push-on', false);
        await loadAll();
      } catch (e) { o.error = e.message || 'No se pudo recuperar el lugar.'; }
      o.busy = false; render(); break;
    }
    case 'rec-saved': store.set(`c100-rec-saved-${st.team.id}`, true); render(); break;
    case 'ob-join': {
      readOb(); if (o.busy) break;
      if (o.code.trim().length !== 6) { o.error = 'El código tiene 6 letras.'; render(); break; }
      if (!o.name.trim()) { o.error = 'Poné tu nombre.'; render(); break; }
      o.busy = true; o.error = ''; render();
      try {
        await D.joinTeam(o.code, o.name.trim(), o.target);
        st.member = await D.myMembership(st.user.id);
        await loadAll();
      } catch (e) { o.error = e.message || 'No se pudo unir al equipo.'; }
      o.busy = false; render(); break;
    }
    default: break;
  }
});

function readOb() {
  const o = st.ob, n = $('#ob-name'), s = $('#ob-start'), c = $('#ob-code'), rc = $('#ob-rec');
  if (rc) o.rec = rc.value.toUpperCase();
  if (n) o.name = n.value;
  if (s && s.value) o.start = s.value;
  if (c) o.code = c.value.toUpperCase();
}

// ---------- Arranque ----------

if ('serviceWorker' in navigator) navigator.serviceWorker.register('sw.js').catch(() => {});
boot();
