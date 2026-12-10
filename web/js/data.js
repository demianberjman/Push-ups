// Datos en Supabase: sesión anónima, carga del equipo, cambios en vivo y cola de envíos sin conexión.
// supabase-js 2.45.4 (UMD) se carga desde vendor/supabase.js en index.html.
const { createClient } = window.supabase;
import { SUPABASE_URL, SUPABASE_KEY } from './config.js';

export const sb = createClient(SUPABASE_URL, SUPABASE_KEY, {
  auth: { persistSession: true, autoRefreshToken: true, storageKey: 'c100-auth' },
});

const OUTBOX_KEY = 'c100-outbox';
const readOutbox = () => { try { return JSON.parse(localStorage.getItem(OUTBOX_KEY)) || []; } catch { return []; } };
const writeOutbox = ops => { try { localStorage.setItem(OUTBOX_KEY, JSON.stringify(ops)); } catch { /* sin almacenamiento */ } };

/** Sesión: si no hay, crea una cuenta anónima para este teléfono. */
export async function ensureSession() {
  const { data } = await sb.auth.getSession();
  if (data.session) {
    // Si la cuenta guardada ya no existe en el servidor, se descarta y se crea otra.
    const { data: u, error } = await sb.auth.getUser();
    if (!error && u.user) return u.user;
    if (error && (error.status === 401 || error.status === 403 || /not exist|invalid/i.test(error.message))) {
      await sb.auth.signOut({ scope: 'local' });
    } else {
      return data.session.user; // sin conexión: se sigue con la sesión guardada
    }
  }
  const { data: d, error } = await sb.auth.signInAnonymously();
  if (error) throw error;
  return d.user;
}

export async function myMembership(uid) {
  const { data, error } = await sb.from('members').select('team_id,user_id,role,name,targets,reminders,tz,updated_at').eq('user_id', uid).maybeSingle();
  if (error) throw error;
  return data;
}

export async function loadTeam(teamId) {
  const [team, members, entries, actas, comodines] = await Promise.all([
    sb.from('teams').select('*').eq('id', teamId).single(),
    sb.from('members').select('team_id,user_id,role,name,targets,reminders,tz,updated_at').eq('team_id', teamId),
    sb.from('entries').select('*').eq('team_id', teamId).order('created_at'),
    sb.from('actas').select('day,payload').eq('team_id', teamId),
    sb.from('comodines').select('*').eq('team_id', teamId),
  ]);
  for (const r of [team, members, entries, actas, comodines]) if (r.error) throw r.error;
  return { team: team.data, members: members.data, entries: entries.data, actas: actas.data, comodines: comodines.data };
}

export function subscribe(teamId, onChange) {
  const ch = sb.channel(`equipo-${teamId}`);
  for (const table of ['entries', 'members', 'actas', 'comodines']) {
    ch.on('postgres_changes', { event: '*', schema: 'public', table, filter: `team_id=eq.${teamId}` }, p => onChange(table, p));
  }
  // Los borrados no se pueden filtrar por equipo: llegan con el id y la app decide si eran suyos.
  ch.on('postgres_changes', { event: 'DELETE', schema: 'public', table: 'entries' }, p => onChange('entries', p));
  ch.subscribe();
  return () => sb.removeChannel(ch);
}

export async function createTeam(club, start, name, target) {
  const { data, error } = await sb.rpc('create_team', { p_club: club, p_start: start, p_name: name, p_target: target });
  if (error) throw error;
  return data;
}

export async function joinTeam(code, name, target) {
  const { data, error } = await sb.rpc('join_team', { p_code: code, p_name: name, p_target: target });
  if (error) throw error;
  return data;
}

// ---------- Escrituras con cola: si no hay conexión, se guardan y se mandan después ----------

async function run(op) {
  let r;
  if (op.type === 'upsertEntry') r = await sb.from('entries').upsert(op.row);
  else if (op.type === 'deleteEntry') r = await sb.from('entries').delete().eq('id', op.id);
  else if (op.type === 'updateMember') r = await sb.from('members').update(op.patch).eq('team_id', op.teamId).eq('role', op.role);
  else if (op.type === 'comodin') r = await sb.from('comodines').insert(op.row);
  if (r && r.error) {
    // Un choque (por ejemplo, el comodín ya usado) no se reintenta.
    if (r.error.code === '23505') return;
    throw r.error;
  }
}

let flushing = false;
export async function flush() {
  if (flushing) return;
  flushing = true;
  try {
    let ops = readOutbox();
    while (ops.length) {
      await run(ops[0]);
      ops = readOutbox().slice(1);
      writeOutbox(ops);
    }
  } catch { /* sin conexión: se reintenta más tarde */ } finally {
    flushing = false;
  }
}

export function enqueue(op) {
  writeOutbox([...readOutbox(), op]);
  return flush();
}

export const pendingOps = () => readOutbox();

/** El primero que cierra el día guarda el acta; si ya existe, queda la que estaba. */
export async function saveActa(teamId, day, payload) {
  const { error } = await sb.from('actas').insert({ team_id: teamId, day, payload });
  if (error && error.code !== '23505') throw error;
}

// ---------- Avisos ----------

export async function savePushSubscription(sub) {
  const { error } = await sb.from('push_subscriptions').upsert({ endpoint: sub.endpoint, subscription: sub });
  if (error) throw error;
}

export async function deletePushSubscription(endpoint) {
  await sb.from('push_subscriptions').delete().eq('endpoint', endpoint);
}

/** Manda un aviso: 'goal' al otro jugador, 'test' a este teléfono. */
export async function notify(type, text) {
  const { data, error } = await sb.functions.invoke('notify', { body: { type, text } });
  if (error) throw error;
  return data;
}

// ---------- Recuperación ----------

/** Vuelve a ocupar el lugar de un jugador en este teléfono, con su código personal. */
export async function recover(code) {
  const { data, error } = await sb.rpc('recover_member', { p_code: code });
  if (error) throw error;
  return data;
}

export async function myRecoveryCode() {
  const { data, error } = await sb.rpc('my_recovery_code');
  if (error) throw error;
  return data;
}
