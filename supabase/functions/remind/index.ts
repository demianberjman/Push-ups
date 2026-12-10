// Recordatorios: corre cada 15 minutos (pg_cron) y avisa a quien tiene un recordatorio en ese
// cuarto de hora y todavía no completó el objetivo del día, en su propia zona horaria.
import { admin, json, sendTo } from '../_shared/push.ts';

type Step = { from: number; value: number };

function localNow(now: Date, tz: string) {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat('en-CA', { timeZone: tz, year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })
      .formatToParts(now).map(p => [p.type, p.value]),
  );
  return { ymd: `${parts.year}-${parts.month}-${parts.day}`, minutes: Number(parts.hour) * 60 + Number(parts.minute) };
}

const daysBetween = (fromYmd: string, toYmd: string) => {
  const [a, b, c] = fromYmd.split('-').map(Number), [x, y, z] = toYmd.split('-').map(Number);
  return Math.round((Date.UTC(x, y - 1, z) - Date.UTC(a, b - 1, c)) / 864e5);
};

function targetOn(steps: Step[], day: number, fallback: number) {
  const sorted = [...(steps ?? [])].sort((p, q) => p.from - q.from);
  let v = sorted[0]?.value ?? fallback;
  for (const s of sorted) if (s.from <= day) v = s.value;
  return v;
}

Deno.serve(async req => {
  if (req.headers.get('x-cron-secret') !== Deno.env.get('CRON_SECRET')) return json({ error: 'No autorizado' }, 401);

  const { data: subs } = await admin.from('push_subscriptions').select('user_id');
  const withPush = new Set((subs ?? []).map(s => s.user_id));
  if (!withPush.size) return json({ sent: 0 });

  const { data: members } = await admin.from('members').select('team_id, user_id, role, targets, reminders, tz, teams(start_date)');
  const now = new Date();
  let sent = 0;
  for (const m of members ?? []) {
    if (!withPush.has(m.user_id)) continue;
    const local = localNow(now, m.tz || 'America/Argentina/Buenos_Aires');
    const slot = Math.floor(local.minutes / 15) * 15;
    const reminders: number[] = m.reminders ?? [];
    if (!reminders.some(r => r >= slot && r < slot + 15)) continue;

    const team = m.teams as unknown as { start_date: string };
    const day = daysBetween(team.start_date, local.ymd);
    if (day < 0) continue;
    const { count: rest } = await admin.from('comodines').select('day', { count: 'exact', head: true }).eq('team_id', m.team_id).eq('day', day);
    if (rest) continue;

    const { data: ents } = await admin.from('entries').select('count').eq('team_id', m.team_id).eq('role', m.role).eq('day', day);
    const total = (ents ?? []).reduce((s, e) => s + e.count, 0);
    const target = targetOn(m.targets, day, m.role === 'owner' ? 100 : 50);
    if (total >= target) continue;

    const last = slot >= Math.max(...reminders) - 14;
    const body = total === 0
      ? `Todavía no cargaste nada hoy. Son ${target} push-ups; el partido cierra a medianoche.`
      : `Te faltan ${target - total} push-ups. El partido cierra a medianoche.`;
    sent += await sendTo([m.user_id], { title: last ? 'Última llamada' : 'Club de las 100', body, tag: 'recordatorio' });
  }
  return json({ sent });
});
