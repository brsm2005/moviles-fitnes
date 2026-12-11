-- Esquema de la tabla workout_sessions en Supabase (PostgreSQL)
-- Ejecuta este script en el SQL Editor de tu proyecto Supabase.

create extension if not exists "pgcrypto";

create table if not exists public.workout_sessions (
  id uuid primary key default gen_random_uuid(),
  activity_type text not null check (activity_type in ('Caminata', 'Carrera', 'Mixta')),
  steps integer not null default 0 check (steps >= 0),
  distance_km double precision not null default 0 check (distance_km >= 0),
  duration_seconds integer not null default 0 check (duration_seconds >= 0),
  calories double precision not null default 0 check (calories >= 0),
  falls_detected integer not null default 0 check (falls_detected >= 0),
  notes text,
  created_at timestamptz not null default now()
);

create index if not exists idx_workout_sessions_created_at
  on public.workout_sessions (created_at desc);

-- Permisos SQL para los roles públicos de Supabase (anon y authenticated)
grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on table public.workout_sessions to anon, authenticated;

-- Habilita Row Level Security (ajusta las políticas según tu esquema de autenticación)
alter table public.workout_sessions enable row level security;

drop policy if exists "Allow anon CRUD workout_sessions" on public.workout_sessions;
create policy "Allow anon CRUD workout_sessions"
  on public.workout_sessions
  for all
  to anon, authenticated
  using (true)
  with check (true);
