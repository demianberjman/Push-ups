// Aviso al otro jugador (por ejemplo, "Gol de Papá. Te toca.") o una prueba al propio teléfono.
// La llama la app con la sesión del jugador; el destinatario se decide acá, no en el teléfono.
import { admin, cors, json, sendTo } from '../_shared/push.ts';

Deno.serve(async req => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return json({ error: 'Método no permitido' }, 405);

  const token = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '');
  const { data: auth } = await admin.auth.getUser(token);
  const user = auth?.user;
  if (!user) return json({ error: 'Sin sesión' }, 401);

  let body: { type?: string; text?: string } = {};
  try { body = await req.json(); } catch { /* sin cuerpo */ }
  const type = body.type === 'test' ? 'test' : 'goal';

  const { data: me } = await admin.from('members').select('team_id, name').eq('user_id', user.id).maybeSingle();
  if (!me) return json({ error: 'No estás en un equipo' }, 400);

  if (type === 'test') {
    const sent = await sendTo([user.id], { title: 'Club de las 100', body: 'Los avisos están funcionando.', tag: 'prueba' });
    return json({ sent });
  }

  const { data: others } = await admin.from('members').select('user_id').eq('team_id', me.team_id).neq('user_id', user.id);
  const text = String(body.text ?? '').trim().slice(0, 200) || `${me.name} completó sus push-ups de hoy.`;
  const sent = await sendTo((others ?? []).map(o => o.user_id), { title: 'Club de las 100', body: text, tag: 'gol' });
  return json({ sent });
});
