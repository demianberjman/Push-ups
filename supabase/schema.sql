-- Club de las 100: base de datos en Supabase.
-- Cada teléfono entra con una cuenta anónima. Un equipo tiene dos jugadores: el que lo crea (owner) y el invitado (guest).
-- Las reglas (RLS) hacen que cada uno solo vea su equipo y solo escriba lo suyo.

create table if not exists public.teams (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  club text not null,
  start_date date not null,
  created_at timestamptz not null default now()
);

create table if not exists public.members (
  team_id uuid not null references public.teams(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('owner', 'guest')),
  name text not null check (char_length(name) between 1 and 20),
  -- Objetivo diario vigente desde cada día: [{"from": 0, "value": 100}, ...]
  targets jsonb not null default '[]'::jsonb,
  -- Horarios de recordatorio en minutos desde medianoche.
  reminders int[] not null default '{1200,1380}',
  tz text not null default 'America/Argentina/Buenos_Aires',
  updated_at timestamptz not null default now(),
  primary key (team_id, role),
  unique (user_id)
);

create table if not exists public.entries (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams(id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  role text not null check (role in ('owner', 'guest')),
  day int not null check (day >= 0),
  count int not null check (count between 1 and 500),
  created_at timestamptz not null default now()
);
create index if not exists entries_team_day on public.entries (team_id, day);

-- El acta de un día cerrado: el primero que lo cierra la guarda y queda fija.
create table if not exists public.actas (
  team_id uuid not null references public.teams(id) on delete cascade,
  day int not null,
  payload jsonb not null,
  created_at timestamptz not null default now(),
  primary key (team_id, day)
);

create table if not exists public.comodines (
  team_id uuid not null references public.teams(id) on delete cascade,
  day int not null,
  role text not null check (role in ('owner', 'guest')),
  created_at timestamptz not null default now(),
  primary key (team_id, day)
);

create table if not exists public.push_subscriptions (
  endpoint text primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  subscription jsonb not null,
  created_at timestamptz not null default now()
);

-- Ayudas para las reglas
create or replace function public.my_team() returns uuid
language sql stable security definer set search_path = public as $$
  select team_id from public.members where user_id = auth.uid()
$$;

create or replace function public.my_role() returns text
language sql stable security definer set search_path = public as $$
  select role from public.members where user_id = auth.uid()
$$;

alter table public.teams enable row level security;
alter table public.members enable row level security;
alter table public.entries enable row level security;
alter table public.actas enable row level security;
alter table public.comodines enable row level security;
alter table public.push_subscriptions enable row level security;

drop policy if exists "ver mi equipo" on public.teams;
create policy "ver mi equipo" on public.teams for select to authenticated using (id = public.my_team());

drop policy if exists "ver jugadores" on public.members;
create policy "ver jugadores" on public.members for select to authenticated using (team_id = public.my_team());
drop policy if exists "editar mis datos" on public.members;
create policy "editar mis datos" on public.members for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid() and team_id = public.my_team());

drop policy if exists "ver cargas" on public.entries;
create policy "ver cargas" on public.entries for select to authenticated using (team_id = public.my_team());
drop policy if exists "cargar lo mio" on public.entries;
create policy "cargar lo mio" on public.entries for insert to authenticated
  with check (team_id = public.my_team() and user_id = auth.uid() and role = public.my_role());
drop policy if exists "corregir lo mio" on public.entries;
create policy "corregir lo mio" on public.entries for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid() and team_id = public.my_team() and role = public.my_role());
drop policy if exists "borrar lo mio" on public.entries;
create policy "borrar lo mio" on public.entries for delete to authenticated using (user_id = auth.uid());

drop policy if exists "ver actas" on public.actas;
create policy "ver actas" on public.actas for select to authenticated using (team_id = public.my_team());
drop policy if exists "guardar actas" on public.actas;
create policy "guardar actas" on public.actas for insert to authenticated with check (team_id = public.my_team());

drop policy if exists "ver comodines" on public.comodines;
create policy "ver comodines" on public.comodines for select to authenticated using (team_id = public.my_team());
drop policy if exists "usar comodin" on public.comodines;
create policy "usar comodin" on public.comodines for insert to authenticated
  with check (team_id = public.my_team() and role = public.my_role());

drop policy if exists "mis avisos" on public.push_subscriptions;
create policy "mis avisos" on public.push_subscriptions for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Crear un equipo: devuelve el código de 6 letras para el invitado.
create or replace function public.create_team(p_club text, p_start date, p_name text, p_target int)
returns text language plpgsql security definer set search_path = public as $$
declare
  v_code text;
  v_team uuid;
  v_chars text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
begin
  if auth.uid() is null then raise exception 'Sin sesión'; end if;
  if exists (select 1 from members where user_id = auth.uid()) then
    raise exception 'Este teléfono ya está en un equipo';
  end if;
  if p_target < 10 or p_target > 100 then raise exception 'El objetivo va de 10 a 100'; end if;
  loop
    v_code := '';
    for i in 1..6 loop
      v_code := v_code || substr(v_chars, 1 + floor(random() * length(v_chars))::int, 1);
    end loop;
    exit when not exists (select 1 from teams where code = v_code);
  end loop;
  insert into teams (code, club, start_date) values (v_code, p_club, p_start) returning id into v_team;
  insert into members (team_id, user_id, role, name, targets)
    values (v_team, auth.uid(), 'owner', left(trim(p_name), 20), jsonb_build_array(jsonb_build_object('from', 0, 'value', p_target)));
  return v_code;
end $$;

-- Unirse con el código.
create or replace function public.join_team(p_code text, p_name text, p_target int)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_team uuid;
begin
  if auth.uid() is null then raise exception 'Sin sesión'; end if;
  if exists (select 1 from members where user_id = auth.uid()) then
    raise exception 'Este teléfono ya está en un equipo';
  end if;
  if p_target < 10 or p_target > 100 then raise exception 'El objetivo va de 10 a 100'; end if;
  select id into v_team from teams where code = upper(trim(p_code));
  if v_team is null then raise exception 'No hay ningún equipo con ese código'; end if;
  if exists (select 1 from members where team_id = v_team and role = 'guest') then
    raise exception 'Ese equipo ya tiene sus dos jugadores';
  end if;
  insert into members (team_id, user_id, role, name, targets)
    values (v_team, auth.uid(), 'guest', left(trim(p_name), 20), jsonb_build_array(jsonb_build_object('from', 0, 'value', p_target)));
  return v_team;
end $$;

revoke all on function public.create_team(text, date, text, int) from public, anon;
revoke all on function public.join_team(text, text, int) from public, anon;
grant execute on function public.create_team(text, date, text, int) to authenticated;
grant execute on function public.join_team(text, text, int) to authenticated;
grant execute on function public.my_team() to authenticated;
grant execute on function public.my_role() to authenticated;

-- Cambios en vivo: cuando el otro carga, la app se actualiza sola.
do $$
begin
  begin alter publication supabase_realtime add table public.entries; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.members; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.actas; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.comodines; exception when duplicate_object then null; end;
end $$;

-- Permisos de tabla para los usuarios con sesión (las reglas RLS de arriba deciden qué filas).
grant usage on schema public to authenticated;
grant select on public.teams to authenticated;
grant select, update on public.members to authenticated;
grant select, insert, update, delete on public.entries to authenticated;
grant select, insert on public.actas to authenticated;
grant select, insert on public.comodines to authenticated;
grant select, insert, update, delete on public.push_subscriptions to authenticated;

-- Las funciones del servidor (avisos y recordatorios) usan la cuenta de servicio.
grant usage on schema public to service_role;
grant all on all tables in schema public to service_role;
alter default privileges in schema public grant all on tables to service_role;

-- Recuperación: cada jugador tiene un código personal para volver a su lugar si borra la app o cambia de teléfono.
create or replace function public.gen_code(n int) returns text language plpgsql volatile as $$
declare
  v text := '';
  chars text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
begin
  for i in 1..n loop v := v || substr(chars, 1 + floor(random() * length(chars))::int, 1); end loop;
  return v;
end $$;

alter table public.members add column if not exists recovery_code text unique default public.gen_code(8);
update public.members set recovery_code = public.gen_code(8) where recovery_code is null;

-- El código de recuperación no se puede leer desde la tabla (ni siquiera el compañero): solo el propio jugador, con esta función.
revoke select on public.members from authenticated;
grant select (team_id, user_id, role, name, targets, reminders, tz, updated_at) on public.members to authenticated;

create or replace function public.my_recovery_code() returns text
language sql stable security definer set search_path = public as $$
  select recovery_code from public.members where user_id = auth.uid()
$$;

create or replace function public.recover_member(p_code text) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_team uuid;
  v_old uuid;
  v_code text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  if auth.uid() is null then raise exception 'Sin sesión'; end if;
  if exists (select 1 from members where user_id = auth.uid()) then
    raise exception 'Este teléfono ya está en un equipo';
  end if;
  select team_id, user_id into v_team, v_old from members where recovery_code = v_code;
  if v_team is null then raise exception 'Ese código no corresponde a ningún jugador'; end if;
  update members set user_id = auth.uid(), updated_at = now() where recovery_code = v_code;
  update entries set user_id = auth.uid() where user_id = v_old;
  delete from push_subscriptions where user_id = v_old;
  return v_team;
end $$;

revoke all on function public.my_recovery_code() from public, anon;
revoke all on function public.recover_member(text) from public, anon;
grant execute on function public.my_recovery_code() to authenticated;
grant execute on function public.recover_member(text) to authenticated;
