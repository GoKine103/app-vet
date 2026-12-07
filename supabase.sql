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
