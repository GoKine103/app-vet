-- App Vet: respaldo online y portal de tutores
create table if not exists public.respaldos (
  user_id uuid primary key references auth.users(id) on delete cascade default auth.uid(),
  datos jsonb not null,
  actualizado timestamptz not null default now()
);
alter table public.respaldos enable row level security;
drop policy if exists "respaldo propio" on public.respaldos;
create policy "respaldo propio" on public.respaldos for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

create table if not exists public.portal (
  token text primary key check (length(token) >= 20),
  user_id uuid not null references auth.users(id) on delete cascade default auth.uid(),
  datos jsonb not null,
  actualizado timestamptz not null default now()
);
alter table public.portal enable row level security;
drop policy if exists "portal propio" on public.portal;
create policy "portal propio" on public.portal for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- El tutor (sin cuenta) solo puede leer la ficha si conoce su enlace secreto
create or replace function public.portal_ver(tok text) returns jsonb
language sql stable security definer set search_path = public as $$
  select datos || jsonb_build_object('actualizado', actualizado) from public.portal where token = tok
$$;
revoke all on function public.portal_ver(text) from public;
grant execute on function public.portal_ver(text) to anon, authenticated;

-- Notas de audio (privadas, una carpeta por usuaria)
insert into storage.buckets (id, name, public) values ('audios', 'audios', false)
  on conflict (id) do nothing;
drop policy if exists "audios propios" on storage.objects;
create policy "audios propios" on storage.objects for all to authenticated
  using (bucket_id = 'audios' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'audios' and (storage.foldername(name))[1] = auth.uid()::text);

-- Permisos de la API (el proyecto no da acceso automático a tablas nuevas)
grant select, insert, update, delete on public.respaldos to authenticated;
grant select, insert, update, delete on public.portal to authenticated;

-- ============================================================
-- Licencias: prueba gratis por días y versión full (activación manual)
-- ============================================================
create table if not exists public.licencias (
  email text primary key check (email = lower(email)),
  nombre text,
  plan text not null default 'prueba' check (plan in ('prueba','full')),
  vence date,               -- null = sin fecha de término
  nota text,
  creado timestamptz not null default now()
);
alter table public.licencias enable row level security;

create table if not exists public.admins (
  email text primary key check (email = lower(email))
);
alter table public.admins enable row level security;

-- Datos de contacto para contratar (los edita la administradora desde la app)
create table if not exists public.ajustes (
  id int primary key default 1 check (id = 1),
  contacto_wa text, contacto_correo text, precio text
);
insert into public.ajustes (id) values (1) on conflict do nothing;
alter table public.ajustes enable row level security;

create or replace function public.es_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from public.admins where email = lower(auth.jwt()->>'email'))
$$;

create or replace function public.licencia_vigente() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from public.licencias
    where email = lower(auth.jwt()->>'email') and (vence is null or vence >= (now() at time zone 'America/Santiago')::date))
$$;

-- Lo que la app consulta al abrir: plan, fecha de término, fecha de hoy del servidor y contacto
create or replace function public.mi_licencia() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'lic', (select to_jsonb(l) - 'nota' from public.licencias l where l.email = lower(auth.jwt()->>'email')),
    'hoy', (now() at time zone 'America/Santiago')::date,
    'admin', public.es_admin(),
    'contacto', (select to_jsonb(a) - 'id' from public.ajustes a where id = 1))
$$;

-- Lista para el panel de administración (incluye si la clienta ya creó su cuenta)
create or replace function public.admin_licencias() returns setof jsonb
language sql stable security definer set search_path = public as $$
  select to_jsonb(l) || jsonb_build_object('cuenta', exists(select 1 from auth.users u where lower(u.email) = l.email))
  from public.licencias l where public.es_admin() order by l.creado desc
$$;

drop policy if exists "licencia propia o admin" on public.licencias;
create policy "licencia propia o admin" on public.licencias for select to authenticated
  using (email = lower(auth.jwt()->>'email') or public.es_admin());
drop policy if exists "admin edita licencias" on public.licencias;
create policy "admin edita licencias" on public.licencias for all to authenticated
  using (public.es_admin()) with check (public.es_admin());
drop policy if exists "admin propio" on public.admins;
create policy "admin propio" on public.admins for select to authenticated using (email = lower(auth.jwt()->>'email'));
drop policy if exists "leer ajustes" on public.ajustes;
create policy "leer ajustes" on public.ajustes for select to authenticated using (true);
drop policy if exists "admin edita ajustes" on public.ajustes;
create policy "admin edita ajustes" on public.ajustes for update to authenticated
  using (public.es_admin()) with check (public.es_admin());

-- Solo pueden crear cuenta los correos que la administradora registró antes
create or replace function public.solo_correos_registrados() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not exists(select 1 from public.licencias where email = lower(new.email)) then
    raise exception 'Correo no habilitado para AlmaVet';
  end if;
  return new;
end $$;
drop trigger if exists solo_registrados on auth.users;
create trigger solo_registrados before insert on auth.users
  for each row execute function public.solo_correos_registrados();

-- El respaldo online solo se guarda con la licencia vigente (al vencer se puede seguir leyendo)
drop policy if exists "respaldo propio" on public.respaldos;
create policy "respaldo propio" on public.respaldos for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid() and public.licencia_vigente());

grant select, insert, update, delete on public.licencias to authenticated;
grant select on public.admins to authenticated;
grant select, update on public.ajustes to authenticated;
grant execute on function public.mi_licencia() to authenticated;
grant execute on function public.admin_licencias() to authenticated;
grant execute on function public.es_admin() to authenticated;
grant execute on function public.licencia_vigente() to authenticated;
revoke execute on function public.solo_correos_registrados() from public, anon, authenticated;

-- Las cuentas que ya existían antes de las licencias quedan full sin término
insert into public.licencias (email, nombre, plan, vence)
  select lower(email), 'Cuenta inicial', 'full', null from auth.users where email is not null
  on conflict (email) do nothing;

-- Para nombrar administradora (correr aparte, con el correo real; no se guarda en este archivo público):
-- insert into public.admins (email) values ('correo@ejemplo.com');
-- insert into public.licencias (email, nombre, plan, vence) values ('correo@ejemplo.com', 'Administración', 'full', null) on conflict (email) do update set plan = 'full', vence = null;

-- Pago por transferencia: datos que ven las clientas al tocar "Activar plan"
alter table public.ajustes add column if not exists transferencia text;
